#include "CGestoGtk.h"

#if defined(__linux__)

#include <gio/gio.h>
#include <string.h>

/*
 * What the settings window needs from GNOME Shell for Gesto's extension: the two extension lists of
 * `org.gnome.shell` and, over the session bus, the shell version and what the shell knows about the extension.
 * Everything on the bus is asynchronous, with a time limit and cancellable; nothing is asked again by itself.
 */

#define SHELL_SCHEMA "org.gnome.shell"
#define SHELL_NAME "org.gnome.Shell"
#define SHELL_PATH "/org/gnome/Shell"
#define SHELL_EXTENSIONS_INTERFACE "org.gnome.Shell.Extensions"

/* ---- Settings ---- */

/* The settings of GNOME Shell, or NULL without the schema or one of the keys: GLib ends the process on a missing
   one, so it is looked up first. */
static GSettings *shell_settings(void) {
    static GSettings *settings = NULL;
    if (settings != NULL) {
        return settings;
    }
    GSettingsSchemaSource *source = g_settings_schema_source_get_default();
    if (source == NULL) {
        return NULL;
    }
    GSettingsSchema *schema = g_settings_schema_source_lookup(source, SHELL_SCHEMA, TRUE);
    if (schema == NULL) {
        return NULL;
    }
    if (g_settings_schema_has_key(schema, "enabled-extensions")
        && g_settings_schema_has_key(schema, "disabled-extensions")
        && g_settings_schema_has_key(schema, "disable-user-extensions")) {
        settings = g_settings_new_full(schema, NULL, NULL);
    }
    g_settings_schema_unref(schema);
    return settings;
}

int gesto_shell_settings_available(void) {
    return shell_settings() != NULL ? 1 : 0;
}

char **gesto_shell_get_list(const char *key) {
    GSettings *settings = shell_settings();
    return settings != NULL ? g_settings_get_strv(settings, key) : NULL;
}

void gesto_shell_free_list(char **list) {
    g_strfreev(list);
}

int gesto_shell_set_list(const char *key, const char *const *values) {
    GSettings *settings = shell_settings();
    if (settings == NULL || !g_settings_set_strv(settings, key, values)) {
        return 0;
    }
    /* Written now, also if the window closes right after. */
    g_settings_sync();
    return 1;
}

int gesto_shell_user_extensions_disabled(void) {
    GSettings *settings = shell_settings();
    return settings != NULL && g_settings_get_boolean(settings, "disable-user-extensions") ? 1 : 0;
}

/* ---- What the running shell says ---- */

typedef struct {
    GCancellable *cancellable;
    GDBusConnection *connection;
    char *uuid;
    char *shell_version;
    int timeout_ms;
    gesto_shell_answer_cb done;
    void *ctx;
    gesto_release release;
} shell_query;

/* The one query that may run. A cancelled one frees itself when its pending call returns. */
static shell_query *running_query = NULL;

static void shell_query_free(shell_query *query) {
    if (running_query == query) {
        running_query = NULL;
    }
    if (query->release != NULL) {
        query->release(query->ctx);
    }
    g_clear_object(&query->cancellable);
    g_clear_object(&query->connection);
    g_free(query->uuid);
    g_free(query->shell_version);
    g_free(query);
}

/* Reports once, unless cancelled, and ends the query. `info` is the a{sv} of the extension or NULL. */
static void shell_query_finish(shell_query *query, GVariant *info) {
    if (!g_cancellable_is_cancelled(query->cancellable)) {
        int answered = info != NULL ? 1 : 0;
        int known = 0;
        int state = 0;
        const char *version = NULL;
        if (info != NULL && g_variant_n_children(info) > 0) {
            known = 1;
            double number = 0;
            if (g_variant_lookup(info, "state", "d", &number)) {
                state = (int)number;
            }
            g_variant_lookup(info, "version-name", "&s", &version);
        }
        query->done(query->ctx, query->shell_version, answered, known, state, version);
    }
    shell_query_free(query);
}

static void extension_info_done(GObject *source, GAsyncResult *result, gpointer user_data) {
    shell_query *query = user_data;
    GVariant *reply = g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), result, NULL);
    GVariant *info = reply != NULL ? g_variant_get_child_value(reply, 0) : NULL;
    shell_query_finish(query, info);
    if (info != NULL) {
        g_variant_unref(info);
    }
    if (reply != NULL) {
        g_variant_unref(reply);
    }
}

static void shell_version_done(GObject *source, GAsyncResult *result, gpointer user_data) {
    shell_query *query = user_data;
    GVariant *reply = g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), result, NULL);
    if (reply != NULL) {
        GVariant *value = NULL;
        g_variant_get(reply, "(v)", &value);
        if (g_variant_is_of_type(value, G_VARIANT_TYPE_STRING)) {
            query->shell_version = g_variant_dup_string(value, NULL);
        }
        g_variant_unref(value);
        g_variant_unref(reply);
    }
    if (g_cancellable_is_cancelled(query->cancellable)) {
        shell_query_free(query);
        return;
    }
    g_dbus_connection_call(query->connection, SHELL_NAME, SHELL_PATH, SHELL_EXTENSIONS_INTERFACE, "GetExtensionInfo",
                           g_variant_new("(s)", query->uuid), G_VARIANT_TYPE("(a{sv})"),
                           G_DBUS_CALL_FLAGS_NO_AUTO_START, query->timeout_ms, query->cancellable,
                           extension_info_done, query);
}

static void session_bus_ready(GObject *source, GAsyncResult *result, gpointer user_data) {
    (void)source;
    shell_query *query = user_data;
    query->connection = g_bus_get_finish(result, NULL);
    if (query->connection == NULL) {
        shell_query_finish(query, NULL);
        return;
    }
    g_dbus_connection_call(query->connection, SHELL_NAME, SHELL_PATH, "org.freedesktop.DBus.Properties", "Get",
                           g_variant_new("(ss)", SHELL_EXTENSIONS_INTERFACE, "ShellVersion"), G_VARIANT_TYPE("(v)"),
                           G_DBUS_CALL_FLAGS_NO_AUTO_START, query->timeout_ms, query->cancellable,
                           shell_version_done, query);
}

void gesto_shell_query_cancel(void) {
    if (running_query != NULL) {
        g_cancellable_cancel(running_query->cancellable);
        running_query = NULL;
    }
}

void gesto_shell_query(const char *uuid, unsigned timeout_ms, gesto_shell_answer_cb done, void *ctx,
                       gesto_release release) {
    gesto_shell_query_cancel();
    shell_query *query = g_new0(shell_query, 1);
    query->cancellable = g_cancellable_new();
    query->uuid = g_strdup(uuid);
    query->timeout_ms = (int)timeout_ms;
    query->done = done;
    query->ctx = ctx;
    query->release = release;
    running_query = query;
    g_bus_get(G_BUS_TYPE_SESSION, query->cancellable, session_bus_ready, query);
}

#endif
