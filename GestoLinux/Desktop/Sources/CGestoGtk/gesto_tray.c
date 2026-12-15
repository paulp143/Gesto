#include "CGestoGtk.h"

#if defined(__linux__)

#include <gio/gio.h>
#include <string.h>
#include <unistd.h>

/*
 * Tray icon (StatusNotifierItem + dbusmenu) and notifications (issue #172). Everything runs on the GLib
 * main loop of the agent; there are no threads.
 */

#define ITEM_PATH "/StatusNotifierItem"
#define MENU_PATH "/MenuBar"
#define ITEM_INTERFACE "org.kde.StatusNotifierItem"
#define MENU_INTERFACE "com.canonical.dbusmenu"
#define WATCHER_NAME "org.kde.StatusNotifierWatcher"
#define WATCHER_PATH "/StatusNotifierWatcher"
#define WATCHER_INTERFACE "org.kde.StatusNotifierWatcher"

/* MENU_UPDATE comes last in the enum so the ids of the older entries stay the same; it is shown first. */
enum { MENU_ROOT = 0, MENU_SETTINGS = 1, MENU_PAUSE = 2, MENU_SEPARATOR = 3, MENU_QUIT = 4, MENU_UPDATE = 5 };

static const char *item_xml =
    "<node><interface name='" ITEM_INTERFACE "'>"
    "<property name='Category' type='s' access='read'/>"
    "<property name='Id' type='s' access='read'/>"
    "<property name='Title' type='s' access='read'/>"
    "<property name='Status' type='s' access='read'/>"
    "<property name='WindowId' type='u' access='read'/>"
    "<property name='IconName' type='s' access='read'/>"
    "<property name='IconPixmap' type='a(iiay)' access='read'/>"
    "<property name='OverlayIconName' type='s' access='read'/>"
    "<property name='OverlayIconPixmap' type='a(iiay)' access='read'/>"
    "<property name='AttentionIconName' type='s' access='read'/>"
    "<property name='AttentionIconPixmap' type='a(iiay)' access='read'/>"
    "<property name='AttentionMovieName' type='s' access='read'/>"
    "<property name='ToolTip' type='(sa(iiay)ss)' access='read'/>"
    "<property name='ItemIsMenu' type='b' access='read'/>"
    "<property name='Menu' type='o' access='read'/>"
    "<method name='ContextMenu'><arg type='i' name='x' direction='in'/><arg type='i' name='y' direction='in'/></method>"
    "<method name='Activate'><arg type='i' name='x' direction='in'/><arg type='i' name='y' direction='in'/></method>"
    "<method name='SecondaryActivate'><arg type='i' name='x' direction='in'/><arg type='i' name='y' direction='in'/></method>"
    "<method name='Scroll'><arg type='i' name='delta' direction='in'/><arg type='s' name='orientation' direction='in'/></method>"
    "<signal name='NewTitle'/><signal name='NewIcon'/><signal name='NewAttentionIcon'/>"
    "<signal name='NewOverlayIcon'/><signal name='NewToolTip'/>"
    "<signal name='NewStatus'><arg type='s' name='status'/></signal>"
    "</interface></node>";

static const char *menu_xml =
    "<node><interface name='" MENU_INTERFACE "'>"
    "<property name='Version' type='u' access='read'/>"
    "<property name='TextDirection' type='s' access='read'/>"
    "<property name='Status' type='s' access='read'/>"
    "<property name='IconThemePath' type='as' access='read'/>"
    "<method name='GetLayout'>"
    "<arg type='i' name='parentId' direction='in'/><arg type='i' name='recursionDepth' direction='in'/>"
    "<arg type='as' name='propertyNames' direction='in'/>"
    "<arg type='u' name='revision' direction='out'/><arg type='(ia{sv}av)' name='layout' direction='out'/></method>"
    "<method name='GetGroupProperties'>"
    "<arg type='ai' name='ids' direction='in'/><arg type='as' name='propertyNames' direction='in'/>"
    "<arg type='a(ia{sv})' name='properties' direction='out'/></method>"
    "<method name='GetProperty'>"
    "<arg type='i' name='id' direction='in'/><arg type='s' name='name' direction='in'/>"
    "<arg type='v' name='value' direction='out'/></method>"
    "<method name='Event'>"
    "<arg type='i' name='id' direction='in'/><arg type='s' name='eventId' direction='in'/>"
    "<arg type='v' name='data' direction='in'/><arg type='u' name='timestamp' direction='in'/></method>"
    "<method name='EventGroup'>"
    "<arg type='a(isvu)' name='events' direction='in'/><arg type='ai' name='idErrors' direction='out'/></method>"
    "<method name='AboutToShow'>"
    "<arg type='i' name='id' direction='in'/><arg type='b' name='needUpdate' direction='out'/></method>"
    "<method name='AboutToShowGroup'>"
    "<arg type='ai' name='ids' direction='in'/>"
    "<arg type='ai' name='updatesNeeded' direction='out'/><arg type='ai' name='idErrors' direction='out'/></method>"
    "<signal name='ItemsPropertiesUpdated'>"
    "<arg type='a(ia{sv})' name='updatedProps'/><arg type='a(ias)' name='removedProps'/></signal>"
    "<signal name='LayoutUpdated'><arg type='u' name='revision'/><arg type='i' name='parent'/></signal>"
    "<signal name='ItemActivationRequested'><arg type='i' name='id'/><arg type='u' name='timestamp'/></signal>"
    "</interface></node>";

static GDBusConnection *connection = NULL;
static GDBusNodeInfo *item_info = NULL;
static GDBusNodeInfo *menu_info = NULL;
static gesto_tray_callbacks callbacks;
static gboolean is_paused = FALSE;
static char *attention = NULL;
/* Label of the entry that points at an update (issue #208); NULL while there is none and the entry is hidden. */
static char *update_label = NULL;
static guint menu_revision = 1;
static char *bus_name = NULL;
static gboolean name_acquired = FALSE;
static gboolean watcher_present = FALSE;
static gboolean registered = FALSE;

/* MARK: Icon */

static const char *status_text(void) {
    return attention != NULL ? "NeedsAttention" : "Active";
}

/* Texts of the tray icon and its menu (issue #265). The shim holds no UI text of its own: Swift passes them once at
   start (gesto_tray_set_texts). They live as long as the process, so they are never freed. */
static char *text_settings, *text_pause, *text_resume, *text_quit, *text_tooltip_active, *text_tooltip_paused;

static const char *or_empty(const char *text) {
    return text != NULL ? text : "";
}

void gesto_tray_set_texts(const char *settings, const char *pause, const char *resume, const char *quit,
                          const char *tooltip_active, const char *tooltip_paused) {
    g_free(text_settings);
    text_settings = g_strdup(settings);
    g_free(text_pause);
    text_pause = g_strdup(pause);
    g_free(text_resume);
    text_resume = g_strdup(resume);
    g_free(text_quit);
    text_quit = g_strdup(quit);
    g_free(text_tooltip_active);
    text_tooltip_active = g_strdup(tooltip_active);
    g_free(text_tooltip_paused);
    text_tooltip_paused = g_strdup(tooltip_paused);
}

static const char *tooltip_text(void) {
    if (attention != NULL) {
        return attention;
    }
    return is_paused ? or_empty(text_tooltip_paused) : or_empty(text_tooltip_active);
}

static GVariant *empty_pixmaps(void) {
    return g_variant_new_array(G_VARIANT_TYPE("(iiay)"), NULL, 0);
}

static GVariant *item_get_property(GDBusConnection *unused, const gchar *sender, const gchar *object_path,
                                   const gchar *interface_name, const gchar *property_name, GError **error,
                                   gpointer user_data) {
    (void)unused; (void)sender; (void)object_path; (void)interface_name; (void)user_data;
    if (g_strcmp0(property_name, "Category") == 0) return g_variant_new_string("ApplicationStatus");
    if (g_strcmp0(property_name, "Id") == 0) return g_variant_new_string("gesto");
    if (g_strcmp0(property_name, "Title") == 0) return g_variant_new_string("Gesto");
    if (g_strcmp0(property_name, "Status") == 0) return g_variant_new_string(status_text());
    if (g_strcmp0(property_name, "WindowId") == 0) return g_variant_new_uint32(0);
    if (g_strcmp0(property_name, "IconName") == 0) return g_variant_new_string("input-mouse");
    if (g_strcmp0(property_name, "IconPixmap") == 0) return empty_pixmaps();
    if (g_strcmp0(property_name, "OverlayIconName") == 0) return g_variant_new_string("");
    if (g_strcmp0(property_name, "OverlayIconPixmap") == 0) return empty_pixmaps();
    if (g_strcmp0(property_name, "AttentionIconName") == 0) return g_variant_new_string("dialog-warning");
    if (g_strcmp0(property_name, "AttentionIconPixmap") == 0) return empty_pixmaps();
    if (g_strcmp0(property_name, "AttentionMovieName") == 0) return g_variant_new_string("");
    if (g_strcmp0(property_name, "ToolTip") == 0) {
        return g_variant_new("(s@a(iiay)ss)", "input-mouse", empty_pixmaps(), "Gesto", tooltip_text());
    }
    if (g_strcmp0(property_name, "ItemIsMenu") == 0) return g_variant_new_boolean(FALSE);
    if (g_strcmp0(property_name, "Menu") == 0) return g_variant_new_object_path(MENU_PATH);
    g_set_error(error, G_DBUS_ERROR, G_DBUS_ERROR_UNKNOWN_PROPERTY, "unknown property %s", property_name);
    return NULL;
}

static void run_callback(gesto_cb callback) {
    if (callback != NULL) {
        callback(callbacks.context);
    }
}

static void item_method_call(GDBusConnection *unused, const gchar *sender, const gchar *object_path,
                             const gchar *interface_name, const gchar *method_name, GVariant *parameters,
                             GDBusMethodInvocation *invocation, gpointer user_data) {
    (void)unused; (void)sender; (void)object_path; (void)interface_name; (void)parameters; (void)user_data;
    /* A left click (Activate) opens the settings; the context menu is drawn by the host from /MenuBar. */
    if (g_strcmp0(method_name, "Activate") == 0 || g_strcmp0(method_name, "SecondaryActivate") == 0) {
        run_callback(callbacks.open_settings);
    }
    g_dbus_method_invocation_return_value(invocation, NULL);
}

static const GDBusInterfaceVTable item_vtable = { item_method_call, item_get_property, NULL, { 0 } };

/* MARK: Menu */

static GVariant *item_properties(int id) {
    GVariantBuilder properties;
    g_variant_builder_init(&properties, G_VARIANT_TYPE("a{sv}"));
    switch (id) {
    case MENU_ROOT:
        g_variant_builder_add(&properties, "{sv}", "children-display", g_variant_new_string("submenu"));
        break;
    case MENU_SETTINGS:
        g_variant_builder_add(&properties, "{sv}", "label", g_variant_new_string(or_empty(text_settings)));
        break;
    case MENU_PAUSE:
        g_variant_builder_add(&properties, "{sv}", "label",
                              g_variant_new_string(is_paused ? or_empty(text_resume) : or_empty(text_pause)));
        break;
    case MENU_SEPARATOR:
        g_variant_builder_add(&properties, "{sv}", "type", g_variant_new_string("separator"));
        break;
    case MENU_QUIT:
        g_variant_builder_add(&properties, "{sv}", "label", g_variant_new_string(or_empty(text_quit)));
        break;
    case MENU_UPDATE:
        g_variant_builder_add(&properties, "{sv}", "label", g_variant_new_string(update_label != NULL ? update_label : ""));
        break;
    default:
        break;
    }
    return g_variant_builder_end(&properties);
}

static gboolean is_known_item(int id) {
    if (id == MENU_UPDATE) {
        return update_label != NULL;
    }
    return id >= MENU_ROOT && id <= MENU_QUIT;
}

/* (ia{sv}av): the item and, for the root, its children, each wrapped in a variant. */
static GVariant *layout_for(int id, gboolean with_children) {
    GVariantBuilder children;
    g_variant_builder_init(&children, G_VARIANT_TYPE("av"));
    if (with_children && id == MENU_ROOT) {
        if (update_label != NULL) {
            g_variant_builder_add(&children, "v", layout_for(MENU_UPDATE, FALSE));
        }
        for (int child = MENU_SETTINGS; child <= MENU_QUIT; child++) {
            g_variant_builder_add(&children, "v", layout_for(child, FALSE));
        }
    }
    return g_variant_new("(i@a{sv}@av)", id, item_properties(id), g_variant_builder_end(&children));
}

static void handle_menu_event(int id, const char *event) {
    if (g_strcmp0(event, "clicked") != 0) {
        return;
    }
    if (id == MENU_SETTINGS || id == MENU_UPDATE) run_callback(callbacks.open_settings);
    else if (id == MENU_PAUSE) run_callback(callbacks.toggle_pause);
    else if (id == MENU_QUIT) run_callback(callbacks.quit);
}

static void menu_method_call(GDBusConnection *unused, const gchar *sender, const gchar *object_path,
                             const gchar *interface_name, const gchar *method_name, GVariant *parameters,
                             GDBusMethodInvocation *invocation, gpointer user_data) {
    (void)unused; (void)sender; (void)object_path; (void)interface_name; (void)user_data;
    if (g_strcmp0(method_name, "GetLayout") == 0) {
        gint parent = 0;
        g_variant_get(parameters, "(ii^as)", &parent, NULL, NULL);
        if (!is_known_item(parent)) {
            g_dbus_method_invocation_return_dbus_error(invocation, "com.canonical.dbusmenu.Error.UnknownItem", "unknown item");
            return;
        }
        g_dbus_method_invocation_return_value(
            invocation, g_variant_new("(u@(ia{sv}av))", menu_revision, layout_for(parent, TRUE)));
    } else if (g_strcmp0(method_name, "GetGroupProperties") == 0) {
        GVariant *ids = NULL;
        g_variant_get(parameters, "(@ai^as)", &ids, NULL);
        GVariantBuilder result;
        g_variant_builder_init(&result, G_VARIANT_TYPE("a(ia{sv})"));
        gsize count = g_variant_n_children(ids);
        if (count == 0) {
            for (int id = MENU_ROOT; id <= MENU_UPDATE; id++) {
                if (is_known_item(id)) {
                    g_variant_builder_add(&result, "(i@a{sv})", id, item_properties(id));
                }
            }
        }
        for (gsize index = 0; index < count; index++) {
            gint32 id = 0;
            g_variant_get_child(ids, index, "i", &id);
            if (is_known_item(id)) {
                g_variant_builder_add(&result, "(i@a{sv})", id, item_properties(id));
            }
        }
        g_variant_unref(ids);
        g_dbus_method_invocation_return_value(invocation, g_variant_new("(@a(ia{sv}))", g_variant_builder_end(&result)));
    } else if (g_strcmp0(method_name, "GetProperty") == 0) {
        gint id = 0;
        const gchar *name = NULL;
        g_variant_get(parameters, "(i&s)", &id, &name);
        GVariant *properties = is_known_item(id) ? item_properties(id) : NULL;
        GVariant *value = properties != NULL ? g_variant_lookup_value(properties, name, NULL) : NULL;
        if (value != NULL) {
            g_dbus_method_invocation_return_value(invocation, g_variant_new("(@v)", g_variant_new_variant(value)));
            g_variant_unref(value);
        } else {
            g_dbus_method_invocation_return_dbus_error(invocation, "com.canonical.dbusmenu.Error.UnknownProperty", "unknown property");
        }
        if (properties != NULL) g_variant_unref(g_variant_ref_sink(properties));
    } else if (g_strcmp0(method_name, "Event") == 0) {
        gint id = 0;
        const gchar *event = NULL;
        GVariant *data = NULL;
        guint32 timestamp = 0;
        g_variant_get(parameters, "(i&svu)", &id, &event, &data, &timestamp);
        handle_menu_event(id, event);
        g_variant_unref(data);
        g_dbus_method_invocation_return_value(invocation, NULL);
    } else if (g_strcmp0(method_name, "EventGroup") == 0) {
        GVariantIter *events = NULL;
        g_variant_get(parameters, "(a(isvu))", &events);
        gint id = 0;
        const gchar *event = NULL;
        GVariant *data = NULL;
        guint32 timestamp = 0;
        while (g_variant_iter_next(events, "(i&svu)", &id, &event, &data, &timestamp)) {
            handle_menu_event(id, event);
            g_variant_unref(data);
        }
        g_variant_iter_free(events);
        g_dbus_method_invocation_return_value(
            invocation, g_variant_new("(@ai)", g_variant_new_array(G_VARIANT_TYPE_INT32, NULL, 0)));
    } else if (g_strcmp0(method_name, "AboutToShow") == 0) {
        g_dbus_method_invocation_return_value(invocation, g_variant_new("(b)", FALSE));
    } else if (g_strcmp0(method_name, "AboutToShowGroup") == 0) {
        g_dbus_method_invocation_return_value(
            invocation, g_variant_new("(@ai@ai)", g_variant_new_array(G_VARIANT_TYPE_INT32, NULL, 0),
                                      g_variant_new_array(G_VARIANT_TYPE_INT32, NULL, 0)));
    } else {
        g_dbus_method_invocation_return_dbus_error(invocation, "org.freedesktop.DBus.Error.UnknownMethod", "unknown method");
    }
}

static GVariant *menu_get_property(GDBusConnection *unused, const gchar *sender, const gchar *object_path,
                                   const gchar *interface_name, const gchar *property_name, GError **error,
                                   gpointer user_data) {
    (void)unused; (void)sender; (void)object_path; (void)interface_name; (void)user_data;
    if (g_strcmp0(property_name, "Version") == 0) return g_variant_new_uint32(3);
    if (g_strcmp0(property_name, "TextDirection") == 0) return g_variant_new_string("ltr");
    if (g_strcmp0(property_name, "Status") == 0) return g_variant_new_string("normal");
    if (g_strcmp0(property_name, "IconThemePath") == 0) return g_variant_new_strv(NULL, 0);
    g_set_error(error, G_DBUS_ERROR, G_DBUS_ERROR_UNKNOWN_PROPERTY, "unknown property %s", property_name);
    return NULL;
}

static const GDBusInterfaceVTable menu_vtable = { menu_method_call, menu_get_property, NULL, { 0 } };

/* MARK: Watcher */

static void register_done(GObject *source, GAsyncResult *result, gpointer user_data) {
    (void)user_data;
    GError *error = NULL;
    GVariant *reply = g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), result, &error);
    if (reply != NULL) {
        g_variant_unref(reply);
    }
    g_clear_error(&error);
}

/* The watcher may appear after the icon (the GNOME extension starts late) and may restart: register
   whenever both our name and a watcher exist. */
static void register_with_watcher(void) {
    if (connection == NULL || !name_acquired || !watcher_present || registered) {
        return;
    }
    registered = TRUE;
    g_dbus_connection_call(connection, WATCHER_NAME, WATCHER_PATH, WATCHER_INTERFACE, "RegisterStatusNotifierItem",
                           g_variant_new("(s)", bus_name), NULL, G_DBUS_CALL_FLAGS_NONE, -1, NULL, register_done, NULL);
}

static void on_name_acquired(GDBusConnection *unused, const gchar *name, gpointer user_data) {
    (void)unused; (void)name; (void)user_data;
    name_acquired = TRUE;
    register_with_watcher();
}

static void on_name_lost(GDBusConnection *unused, const gchar *name, gpointer user_data) {
    (void)unused; (void)name; (void)user_data;
    name_acquired = FALSE;
    registered = FALSE;
}

static void on_watcher_appeared(GDBusConnection *unused, const gchar *name, const gchar *owner, gpointer user_data) {
    (void)unused; (void)name; (void)owner; (void)user_data;
    watcher_present = TRUE;
    registered = FALSE;
    register_with_watcher();
}

static void on_watcher_vanished(GDBusConnection *unused, const gchar *name, gpointer user_data) {
    (void)unused; (void)name; (void)user_data;
    watcher_present = FALSE;
    registered = FALSE;
}

static gboolean watcher_exists(void) {
    GVariant *reply = g_dbus_connection_call_sync(
        connection, "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner",
        g_variant_new("(s)", WATCHER_NAME), G_VARIANT_TYPE("(b)"), G_DBUS_CALL_FLAGS_NONE, 2000, NULL, NULL);
    gboolean exists = FALSE;
    if (reply != NULL) {
        g_variant_get(reply, "(b)", &exists);
        g_variant_unref(reply);
    }
    return exists;
}

/* MARK: Public API */

int gesto_tray_start(const gesto_tray_callbacks *tray_callbacks) {
    if (connection != NULL) {
        return watcher_present ? 1 : 0;
    }
    GError *error = NULL;
    GDBusConnection *bus = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, &error);
    if (bus == NULL) {
        g_clear_error(&error);
        return 0;
    }
    callbacks = *tray_callbacks;
    item_info = g_dbus_node_info_new_for_xml(item_xml, NULL);
    menu_info = g_dbus_node_info_new_for_xml(menu_xml, NULL);
    if (item_info == NULL || menu_info == NULL
        || g_dbus_connection_register_object(bus, ITEM_PATH, g_dbus_node_info_lookup_interface(item_info, ITEM_INTERFACE),
                                             &item_vtable, NULL, NULL, &error) == 0
        || g_dbus_connection_register_object(bus, MENU_PATH, g_dbus_node_info_lookup_interface(menu_info, MENU_INTERFACE),
                                             &menu_vtable, NULL, NULL, &error) == 0) {
        g_clear_error(&error);
        g_object_unref(bus);
        return 0;
    }
    connection = bus;
    bus_name = g_strdup_printf("org.kde.StatusNotifierItem-%d-1", (int)getpid());
    g_bus_own_name_on_connection(connection, bus_name, G_BUS_NAME_OWNER_FLAGS_NONE, on_name_acquired, on_name_lost, NULL, NULL);
    g_bus_watch_name_on_connection(connection, WATCHER_NAME, G_BUS_NAME_WATCHER_FLAGS_NONE, on_watcher_appeared,
                                   on_watcher_vanished, NULL, NULL);
    return watcher_exists() ? 1 : 0;
}

static void emit_signal(const char *path, const char *interface, const char *name, GVariant *parameters) {
    g_dbus_connection_emit_signal(connection, NULL, path, interface, name, parameters, NULL);
}

void gesto_tray_set_state(int paused, const char *new_attention) {
    gboolean pause_changed = (paused != 0) != is_paused;
    gboolean attention_changed = g_strcmp0(attention, new_attention) != 0;
    if (!pause_changed && !attention_changed) {
        return;
    }
    is_paused = paused != 0;
    g_free(attention);
    attention = g_strdup(new_attention);
    if (connection == NULL) {
        return;
    }
    if (attention_changed) {
        emit_signal(ITEM_PATH, ITEM_INTERFACE, "NewStatus", g_variant_new("(s)", status_text()));
    }
    emit_signal(ITEM_PATH, ITEM_INTERFACE, "NewToolTip", NULL);
    if (pause_changed) {
        /* The label of the pause entry changed: hosts read the layout again. */
        menu_revision++;
        emit_signal(MENU_PATH, MENU_INTERFACE, "LayoutUpdated", g_variant_new("(ui)", menu_revision, 0));
    }
}

void gesto_tray_set_update(const char *label) {
    if (g_strcmp0(update_label, label) == 0) {
        return;
    }
    g_free(update_label);
    update_label = g_strdup(label);
    if (connection == NULL) {
        return;
    }
    /* An entry appeared, vanished or changed its text: hosts read the layout again. */
    menu_revision++;
    emit_signal(MENU_PATH, MENU_INTERFACE, "LayoutUpdated", g_variant_new("(ui)", menu_revision, 0));
}

static void notify_done(GObject *source, GAsyncResult *result, gpointer user_data) {
    (void)user_data;
    GError *error = NULL;
    GVariant *reply = g_dbus_connection_call_finish(G_DBUS_CONNECTION(source), result, &error);
    if (reply != NULL) {
        g_variant_unref(reply);
    }
    g_clear_error(&error);
}

void gesto_notify(const char *summary, const char *body) {
    GError *error = NULL;
    GDBusConnection *bus = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, &error);
    if (bus == NULL) {
        g_clear_error(&error);
        return;
    }
    GVariant *parameters = g_variant_new(
        "(susss@as@a{sv}i)", "Gesto", (guint32)0, "input-mouse", summary != NULL ? summary : "", body != NULL ? body : "",
        g_variant_new_strv(NULL, 0), g_variant_new_array(G_VARIANT_TYPE("{sv}"), NULL, 0), (gint32)-1);
    g_dbus_connection_call(bus, "org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                           "org.freedesktop.Notifications", "Notify", parameters, NULL, G_DBUS_CALL_FLAGS_NONE, -1,
                           NULL, notify_done, NULL);
    g_object_unref(bus);
}

#endif
