#include "CGestoGtk.h"

#if defined(__linux__)

#include <gio/gio.h>
#include <string.h>

/*
 * Reads the page of a browser over the accessibility bus (AT-SPI), through GDBus (issue #336).
 *
 * Nothing here runs before `gesto_atspi_open`, which the agent calls only while the daemon asks for the page
 * (`page-watch 1`): no connection, no subscription, no call. `gesto_atspi_close` ends everything again.
 *
 * Privacy: the only interfaces used are `Accessible` (children, role name, state, relations) and `Document` (the
 * one attribute `URI`). The `Text` interface is never used, because normal entries return their content in plain
 * text through it. Nothing here stores, logs or prints an answer; they only pass through the reply callback.
 *
 * Every call is asynchronous and cancelled by `gesto_atspi_close`. A callback runs at most once and only while the
 * connection is open; its release function runs exactly once, whatever happens.
 */

#define GESTO_ATSPI_MAXIMUM_CHILDREN 256
#define GESTO_ATSPI_CALL_TIMEOUT_MS 300
/* The registry may answer RegisterEvent more slowly than a read (the calls use NO_AUTO_START, so nothing is started
   for them: a registry that is not running fails them at once). */
#define GESTO_ATSPI_REGISTER_TIMEOUT_MS 1500
/* The events that are subscribed (`atspi_events`). */
#define GESTO_ATSPI_EVENTS 5

struct gesto_atspi {
    gint refs;
    gboolean closed;
    GCancellable *cancellable;
    GDBusConnection *connection;
    guint subscriptions[GESTO_ATSPI_EVENTS];
    /* The handler of "closed" of the connection, 0 once it is taken off. */
    gulong closed_handler;
    /* RegisterEvent calls that are not answered yet. */
    int registering;
    /* Bit n: the registration of event n failed and was not repeated successfully since. */
    int failed_mask;
    /* The bus name whose events count, NULL for all. */
    char *event_sender;
    gesto_int_cb connected;
    void *connected_ctx;
    gesto_release connected_release;
    gesto_int_cb event;
    void *event_ctx;
    gesto_release event_release;
};

typedef struct gesto_atspi gesto_atspi;

static void atspi_unref(gesto_atspi *atspi) {
    if (--atspi->refs > 0) {
        return;
    }
    g_clear_object(&atspi->cancellable);
    g_clear_object(&atspi->connection);
    g_free(atspi->event_sender);
    g_free(atspi);
}

/* Runs the release of the connect callback once. */
static void atspi_drop_connected(gesto_atspi *atspi) {
    gesto_release release = atspi->connected_release;
    void *ctx = atspi->connected_ctx;
    atspi->connected = NULL;
    atspi->connected_release = NULL;
    atspi->connected_ctx = NULL;
    if (release != NULL) {
        release(ctx);
    }
}

static void atspi_connect_done(gesto_atspi *atspi, int ok) {
    gesto_int_cb callback = atspi->connected;
    void *ctx = atspi->connected_ctx;
    if (callback != NULL && !atspi->closed) {
        callback(ctx, ok);
    }
    atspi_drop_connected(atspi);
}

/* ---- Events ---- */

static void atspi_event(GDBusConnection *connection, const gchar *sender, const gchar *path, const gchar *interface,
                        const gchar *signal, GVariant *parameters, gpointer data) {
    (void)connection;
    (void)path;
    (void)interface;
    (void)parameters;
    gesto_atspi *atspi = data;
    /* Once the browser of the page is known, the changes that other apps and elements report are dropped here,
       unread: the parameters are never looked at, only the name of the sender. */
    if (atspi->event_sender != NULL && (sender == NULL || strcmp(sender, atspi->event_sender) != 0)) {
        return;
    }
    /* Without a known browser every sender counts, also for a window that became active: if the first read already
       met the open menu, no page is known yet, and this event is what brings the read after the menu closed. Other
       apps cost little then, because the daemon ends the watch when no browser is in front. */
    if (!atspi->closed && atspi->event != NULL) {
        /* Only the name of the signal tells a new title (PropertyChange, subscribed for "accessible-name" only) from
           the others; what the signal carries is never looked at. */
        int kind = (signal != NULL && strcmp(signal, "PropertyChange") == 0) ? GESTO_ATSPI_NAME_EVENT : GESTO_ATSPI_EVENT;
        atspi->event(atspi->event_ctx, kind);
    }
}

/* The bus went away (the accessibility bus ended, or its peer vanished) while the watch runs. */
static void atspi_connection_closed(GDBusConnection *connection, gboolean remote_peer_vanished, GError *error,
                                    gpointer data) {
    (void)connection;
    (void)remote_peer_vanished;
    (void)error;
    gesto_atspi *atspi = data;
    if (!atspi->closed && atspi->event != NULL) {
        atspi->event(atspi->event_ctx, GESTO_ATSPI_LOST);
    }
}

/* Only these five events say that the visible page may have changed: a tab or a selection in a list changed, a
   title changed, a document finished loading, a window became active (the browser's, after its menu closed; only the
   name of the event is used). The registry is told which events are wanted, and the match rules
   keep the rest away from this process. */
static const struct {
    const char *interface;
    const char *member;
    const char *argument;
    const char *registered;
} atspi_events[GESTO_ATSPI_EVENTS] = {
    {"org.a11y.atspi.Event.Object", "StateChanged", "selected", "object:state-changed:selected"},
    {"org.a11y.atspi.Event.Object", "SelectionChanged", NULL, "object:selection-changed"},
    {"org.a11y.atspi.Event.Object", "PropertyChange", "accessible-name", "object:property-change:accessible-name"},
    {"org.a11y.atspi.Event.Document", "LoadComplete", NULL, "document:load-complete"},
    {"org.a11y.atspi.Event.Window", "Activate", NULL, "window:activate"},
};

typedef struct {
    gesto_atspi *atspi;
    int index;
} atspi_registration;

/* The answer to one RegisterEvent call. A failed one does not end the connection: the page can still be read on
   request, only the events are missing, and `gesto_atspi_register_missing` asks for them again. The caller hears
   "connected" (1: all events registered, 2: some are missing) when the first five calls were answered. */
static void atspi_register_ready(GObject *source, GAsyncResult *result, gpointer data) {
    atspi_registration *registration = data;
    gesto_atspi *atspi = registration->atspi;
    GError *error = NULL;
    GVariant *reply = g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), result, &error);
    g_clear_error(&error);
    if (reply == NULL) {
        atspi->failed_mask |= 1 << registration->index;
    } else {
        atspi->failed_mask &= ~(1 << registration->index);
        g_variant_unref(reply);
    }
    g_free(registration);
    if (--atspi->registering == 0) {
        if (atspi->connected != NULL) {
            atspi_connect_done(atspi, atspi->failed_mask != 0 ? 2 : 1);
        } else if (atspi->failed_mask == 0 && !atspi->closed && atspi->event != NULL) {
            /* The missing events were registered by a later try. */
            atspi->event(atspi->event_ctx, GESTO_ATSPI_EVENTS_COMPLETE);
        }
    }
    atspi_unref(atspi);
}

static void atspi_register(gesto_atspi *atspi, int index) {
    atspi_registration *registration = g_new0(atspi_registration, 1);
    registration->atspi = atspi;
    registration->index = index;
    atspi->refs++;
    g_dbus_connection_call(atspi->connection, "org.a11y.atspi.Registry", "/org/a11y/atspi/registry",
                           "org.a11y.atspi.Registry", "RegisterEvent",
                           g_variant_new("(sass)", atspi_events[index].registered, NULL, ""), NULL,
                           G_DBUS_CALL_FLAGS_NO_AUTO_START, GESTO_ATSPI_REGISTER_TIMEOUT_MS, atspi->cancellable,
                           atspi_register_ready, registration);
}

static void atspi_subscribe(gesto_atspi *atspi) {
    atspi->registering = GESTO_ATSPI_EVENTS;
    for (int index = 0; index < GESTO_ATSPI_EVENTS; index++) {
        atspi->subscriptions[index] = g_dbus_connection_signal_subscribe(
            atspi->connection, NULL, atspi_events[index].interface, atspi_events[index].member, NULL,
            atspi_events[index].argument, G_DBUS_SIGNAL_FLAGS_NONE, atspi_event, atspi, NULL);
        atspi_register(atspi, index);
    }
}

void gesto_atspi_register_missing(void *handle) {
    gesto_atspi *atspi = handle;
    if (atspi == NULL || atspi->closed || atspi->connection == NULL || atspi->registering != 0) {
        return;
    }
    for (int index = 0; index < GESTO_ATSPI_EVENTS; index++) {
        if ((atspi->failed_mask & (1 << index)) != 0) {
            atspi->registering++;
            atspi_register(atspi, index);
        }
    }
}

void gesto_atspi_set_event_sender(void *handle, const char *bus) {
    gesto_atspi *atspi = handle;
    if (atspi == NULL || atspi->closed) {
        return;
    }
    g_free(atspi->event_sender);
    atspi->event_sender = (bus != NULL && g_dbus_is_name(bus)) ? g_strdup(bus) : NULL;
}

int gesto_atspi_failed_events(void *handle) {
    gesto_atspi *atspi = handle;
    return atspi == NULL ? 0 : atspi->failed_mask;
}

static void atspi_unsubscribe(gesto_atspi *atspi) {
    for (int index = 0; index < GESTO_ATSPI_EVENTS; index++) {
        if (atspi->subscriptions[index] != 0 && atspi->connection != NULL) {
            g_dbus_connection_signal_unsubscribe(atspi->connection, atspi->subscriptions[index]);
        }
        atspi->subscriptions[index] = 0;
    }
}

/* ---- Connecting: session bus, address of the accessibility bus, the bus itself ---- */

static void atspi_bus_ready(GObject *source, GAsyncResult *result, gpointer data) {
    gesto_atspi *atspi = data;
    GError *error = NULL;
    GDBusConnection *connection = g_dbus_connection_new_for_address_finish(result, &error);
    (void)source;
    g_clear_error(&error);
    if (connection == NULL || atspi->closed) {
        if (connection != NULL) {
            g_dbus_connection_close(connection, NULL, NULL, NULL);
            g_object_unref(connection);
        }
        atspi_connect_done(atspi, 0);
        atspi_unref(atspi);
        return;
    }
    atspi->connection = connection;
    atspi->closed_handler = g_signal_connect(atspi->connection, "closed", G_CALLBACK(atspi_connection_closed), atspi);
    /* The caller hears "connected" when the four registrations were answered (atspi_register_ready). */
    atspi_subscribe(atspi);
    atspi_unref(atspi);
}

static void atspi_address_ready(GObject *source, GAsyncResult *result, gpointer data) {
    gesto_atspi *atspi = data;
    GError *error = NULL;
    GVariant *reply = g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), result, &error);
    g_clear_error(&error);
    const gchar *address = NULL;
    if (reply != NULL) {
        g_variant_get(reply, "(&s)", &address);
    }
    if (address == NULL || address[0] == '\0' || atspi->closed) {
        if (reply != NULL) {
            g_variant_unref(reply);
        }
        atspi_connect_done(atspi, 0);
        atspi_unref(atspi);
        return;
    }
    g_dbus_connection_new_for_address(address,
                                      G_DBUS_CONNECTION_FLAGS_AUTHENTICATION_CLIENT |
                                          G_DBUS_CONNECTION_FLAGS_MESSAGE_BUS_CONNECTION,
                                      NULL, atspi->cancellable, atspi_bus_ready, atspi);
    g_variant_unref(reply);
}

static void atspi_session_ready(GObject *source, GAsyncResult *result, gpointer data) {
    gesto_atspi *atspi = data;
    GError *error = NULL;
    GDBusConnection *session = g_bus_get_finish(result, &error);
    (void)source;
    g_clear_error(&error);
    if (session == NULL || atspi->closed) {
        if (session != NULL) {
            g_object_unref(session);
        }
        atspi_connect_done(atspi, 0);
        atspi_unref(atspi);
        return;
    }
    g_dbus_connection_call(session, "org.a11y.Bus", "/org/a11y/bus", "org.a11y.Bus", "GetAddress", NULL,
                           G_VARIANT_TYPE("(s)"), G_DBUS_CALL_FLAGS_NO_AUTO_START, GESTO_ATSPI_CALL_TIMEOUT_MS * 3,
                           atspi->cancellable, atspi_address_ready, atspi);
    /* The shared session connection stays with GIO; the call holds its own reference until it is answered. */
    g_object_unref(session);
}

void *gesto_atspi_open(gesto_int_cb connected, void *connected_ctx, gesto_release connected_release,
                       gesto_int_cb event, void *event_ctx, gesto_release event_release) {
    gesto_atspi *atspi = g_new0(gesto_atspi, 1);
    atspi->refs = 2; /* the handle, and the connect that is under way */
    atspi->cancellable = g_cancellable_new();
    atspi->connected = connected;
    atspi->connected_ctx = connected_ctx;
    atspi->connected_release = connected_release;
    atspi->event = event;
    atspi->event_ctx = event_ctx;
    atspi->event_release = event_release;
    g_bus_get(G_BUS_TYPE_SESSION, atspi->cancellable, atspi_session_ready, atspi);
    return atspi;
}

void gesto_atspi_close(void *handle) {
    gesto_atspi *atspi = handle;
    if (atspi == NULL || atspi->closed) {
        return;
    }
    atspi->closed = TRUE;
    g_cancellable_cancel(atspi->cancellable);
    atspi_unsubscribe(atspi);
    if (atspi->connection != NULL) {
        /* Off before the own close, which would otherwise be reported as a loss. */
        if (atspi->closed_handler != 0) {
            g_signal_handler_disconnect(atspi->connection, atspi->closed_handler);
            atspi->closed_handler = 0;
        }
        g_dbus_connection_close(atspi->connection, NULL, NULL, NULL);
    }
    if (atspi->event_release != NULL) {
        gesto_release release = atspi->event_release;
        void *ctx = atspi->event_ctx;
        atspi->event = NULL;
        atspi->event_release = NULL;
        atspi->event_ctx = NULL;
        release(ctx);
    }
    atspi_unref(atspi);
}

/* ---- Calls ---- */

typedef struct {
    gesto_atspi *atspi;
    int kind;
    gesto_atspi_reply_cb callback;
    void *ctx;
    gesto_release release;
} atspi_call;

static void atspi_call_end(atspi_call *call) {
    if (call->release != NULL) {
        call->release(call->ctx);
    }
    atspi_unref(call->atspi);
    g_free(call);
}

static void atspi_call_ready(GObject *source, GAsyncResult *result, gpointer data) {
    atspi_call *call = data;
    GError *error = NULL;
    GVariant *reply = g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), result, &error);
    g_clear_error(&error);
    if (call->atspi->closed || call->callback == NULL) {
        if (reply != NULL) {
            g_variant_unref(reply);
        }
        atspi_call_end(call);
        return;
    }
    if (reply == NULL) {
        call->callback(call->ctx, 0, 0, 0, NULL);
        atspi_call_end(call);
        return;
    }
    switch (call->kind) {
    case GESTO_ATSPI_CHILDREN: {
        GVariant *list = g_variant_get_child_value(reply, 0);
        gsize count = g_variant_n_children(list);
        if (count > GESTO_ATSPI_MAXIMUM_CHILDREN) {
            count = GESTO_ATSPI_MAXIMUM_CHILDREN;
        }
        const char **strings = g_new0(const char *, count * 2 + 1);
        gsize filled = 0;
        for (gsize index = 0; index < count; index++) {
            const gchar *bus = NULL;
            const gchar *path = NULL;
            g_variant_get_child(list, index, "(&s&o)", &bus, &path);
            if (bus != NULL && path != NULL) {
                strings[filled * 2] = bus;
                strings[filled * 2 + 1] = path;
                filled++;
            }
        }
        call->callback(call->ctx, 1, 0, (unsigned)(filled * 2), strings);
        g_free(strings);
        g_variant_unref(list);
        break;
    }
    case GESTO_ATSPI_STATE: {
        GVariant *words = g_variant_get_child_value(reply, 0);
        guint64 number = 0;
        gsize count = g_variant_n_children(words);
        for (gsize index = 0; index < count && index < 2; index++) {
            guint32 word = 0;
            g_variant_get_child(words, index, "u", &word);
            number |= ((guint64)word) << (32 * index);
        }
        call->callback(call->ctx, 1, number, 0, NULL);
        g_variant_unref(words);
        break;
    }
    case GESTO_ATSPI_ROLE_NAME:
    case GESTO_ATSPI_DOCUMENT_URI: {
        const gchar *text = NULL;
        g_variant_get(reply, "(&s)", &text);
        const char *strings[1] = {text != NULL ? text : ""};
        call->callback(call->ctx, 1, 0, 1, strings);
        break;
    }
    default:
        call->callback(call->ctx, 1, 0, 0, NULL);
        break;
    }
    g_variant_unref(reply);
    atspi_call_end(call);
}

void gesto_atspi_call(void *handle, int kind, const char *bus, const char *path, int timeout_ms,
                      gesto_atspi_reply_cb callback, void *ctx, gesto_release release) {
    gesto_atspi *atspi = handle;
    const char *interface = "org.a11y.atspi.Accessible";
    const char *method = NULL;
    const char *reply_type = NULL;
    GVariant *parameters = NULL;
    switch (kind) {
    case GESTO_ATSPI_CHILDREN:
        method = "GetChildren";
        reply_type = "(a(so))";
        break;
    case GESTO_ATSPI_ROLE_NAME:
        method = "GetRoleName";
        reply_type = "(s)";
        break;
    case GESTO_ATSPI_STATE:
        method = "GetState";
        reply_type = "(au)";
        break;
    case GESTO_ATSPI_DOCUMENT_URI:
        interface = "org.a11y.atspi.Document";
        method = "GetAttributeValue";
        reply_type = "(s)";
        parameters = g_variant_new("(s)", "URI");
        break;
    case GESTO_ATSPI_RELATIONS:
        method = "GetRelationSet";
        reply_type = "(a(ua(so)))";
        break;
    default:
        break;
    }
    if (atspi == NULL || atspi->closed || atspi->connection == NULL || method == NULL || bus == NULL ||
        path == NULL || !g_dbus_is_name(bus) || !g_variant_is_object_path(path)) {
        if (parameters != NULL) {
            g_variant_unref(g_variant_ref_sink(parameters));
        }
        /* Answered at once, so the caller never waits for a call that was not made. */
        if (callback != NULL && atspi != NULL && !atspi->closed) {
            callback(ctx, 0, 0, 0, NULL);
        }
        if (release != NULL) {
            release(ctx);
        }
        return;
    }
    atspi_call *call = g_new0(atspi_call, 1);
    atspi->refs++;
    call->atspi = atspi;
    call->kind = kind;
    call->callback = callback;
    call->ctx = ctx;
    call->release = release;
    g_dbus_connection_call(atspi->connection, bus, path, interface, method, parameters, G_VARIANT_TYPE(reply_type),
                           G_DBUS_CALL_FLAGS_NO_AUTO_START, timeout_ms > 0 ? timeout_ms : GESTO_ATSPI_CALL_TIMEOUT_MS,
                           atspi->cancellable, atspi_call_ready, call);
}

#endif
