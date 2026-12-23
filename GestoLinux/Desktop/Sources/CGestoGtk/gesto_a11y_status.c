#include "CGestoGtk.h"

#if defined(__linux__)

#include <gio/gio.h>

/*
 * The accessibility services of the account, as the settings window switches them for the website list (issue #336):
 * the property `IsEnabled` of `org.a11y.Status` at `org.a11y.Bus` on the session bus. Browsers build their tree for
 * AT-SPI only when it is on.
 *
 * Only `IsEnabled` is ever set. The property that tells apps that a screen reader runs is never set, only read (by
 * `gesto_a11y_status_screen_reader_get`, before the services are turned off again). The calls wait for the answer, at
 * most `GESTO_A11Y_TIMEOUT_MS`, and are made only in the settings window: on a click, and once when the tab opens
 * with the switch on. Never in a loop and never by the daemon or the agent.
 */

#define GESTO_A11Y_TIMEOUT_MS 3000

static GDBusConnection *a11y_session(void) {
    GError *error = NULL;
    GDBusConnection *session = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, &error);
    g_clear_error(&error);
    return session;
}

int gesto_a11y_status_get(void) {
    GDBusConnection *session = a11y_session();
    if (session == NULL) {
        return -1;
    }
    GError *error = NULL;
    GVariant *reply = g_dbus_connection_call_sync(
        session, "org.a11y.Bus", "/org/a11y/bus", "org.freedesktop.DBus.Properties", "Get",
        g_variant_new("(ss)", "org.a11y.Status", "IsEnabled"), G_VARIANT_TYPE("(v)"), G_DBUS_CALL_FLAGS_NONE,
        GESTO_A11Y_TIMEOUT_MS, NULL, &error);
    g_clear_error(&error);
    g_object_unref(session);
    if (reply == NULL) {
        return -1;
    }
    GVariant *boxed = NULL;
    g_variant_get(reply, "(v)", &boxed);
    int result = -1;
    if (boxed != NULL && g_variant_is_of_type(boxed, G_VARIANT_TYPE_BOOLEAN)) {
        result = g_variant_get_boolean(boxed) ? 1 : 0;
    }
    if (boxed != NULL) {
        g_variant_unref(boxed);
    }
    g_variant_unref(reply);
    return result;
}

int gesto_a11y_status_screen_reader_get(void) {
    GDBusConnection *session = a11y_session();
    if (session == NULL) {
        return -1;
    }
    GError *error = NULL;
    GVariant *reply = g_dbus_connection_call_sync(
        session, "org.a11y.Bus", "/org/a11y/bus", "org.freedesktop.DBus.Properties", "Get",
        g_variant_new("(ss)", "org.a11y.Status", "ScreenReaderEnabled"), G_VARIANT_TYPE("(v)"),
        G_DBUS_CALL_FLAGS_NONE, GESTO_A11Y_TIMEOUT_MS, NULL, &error);
    g_clear_error(&error);
    g_object_unref(session);
    if (reply == NULL) {
        return -1;
    }
    GVariant *boxed = NULL;
    g_variant_get(reply, "(v)", &boxed);
    int result = -1;
    if (boxed != NULL && g_variant_is_of_type(boxed, G_VARIANT_TYPE_BOOLEAN)) {
        result = g_variant_get_boolean(boxed) ? 1 : 0;
    }
    if (boxed != NULL) {
        g_variant_unref(boxed);
    }
    g_variant_unref(reply);
    return result;
}

int gesto_a11y_status_set(int enabled) {
    GDBusConnection *session = a11y_session();
    if (session == NULL) {
        return 0;
    }
    GError *error = NULL;
    GVariant *reply = g_dbus_connection_call_sync(
        session, "org.a11y.Bus", "/org/a11y/bus", "org.freedesktop.DBus.Properties", "Set",
        g_variant_new("(ssv)", "org.a11y.Status", "IsEnabled", g_variant_new_boolean(enabled != 0)), NULL,
        G_DBUS_CALL_FLAGS_NONE, GESTO_A11Y_TIMEOUT_MS, NULL, &error);
    g_clear_error(&error);
    g_object_unref(session);
    if (reply == NULL) {
        return 0;
    }
    g_variant_unref(reply);
    return 1;
}

#endif
