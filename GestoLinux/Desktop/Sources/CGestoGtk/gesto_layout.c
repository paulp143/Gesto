#include "CGestoGtk.h"

#if defined(__linux__)

#include <gtk/gtk.h>
#include <gdk/x11/gdkx.h>
#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <string.h>

/*
 * The active keyboard layout for recording a key combination (issue #345): the same sources as the daemon, read
 * once when a recording starts. Only layout names are read.
 */

#define SOURCES_SCHEMA "org.gnome.desktop.input-sources"

int gesto_x11_layout_rules(unsigned char *buffer, int size) {
    GdkDisplay *display = gdk_display_get_default();
    if (size <= 0 || display == NULL || !GDK_IS_X11_DISPLAY(display)) {
        return 0;
    }
    Display *xdisplay = gdk_x11_display_get_xdisplay(display);
    Atom property = XInternAtom(xdisplay, "_XKB_RULES_NAMES", True);
    if (property == None) {
        return 0;
    }
    Atom type = None;
    int format = 0;
    unsigned long items = 0;
    unsigned long remaining = 0;
    unsigned char *data = NULL;
    if (XGetWindowProperty(xdisplay, DefaultRootWindow(xdisplay), property, 0, 256, False, XA_STRING, &type, &format,
                           &items, &remaining, &data) != Success || data == NULL) {
        return 0;
    }
    int length = 0;
    if (type == XA_STRING && format == 8) {
        length = items < (unsigned long)size ? (int)items : size;
        memcpy(buffer, data, (size_t)length);
    }
    XFree(data);
    return length;
}

/* The id of the first xkb source of `key`, a "a(ss)" value of (type, id). */
static int first_xkb_source(GSettings *settings, const char *key, char *buffer, int size) {
    GVariant *sources = g_settings_get_value(settings, key);
    GVariantIter iterator;
    g_variant_iter_init(&iterator, sources);
    const char *type = NULL;
    const char *id = NULL;
    int length = 0;
    if (g_variant_iter_next(&iterator, "(&s&s)", &type, &id) && g_strcmp0(type, "xkb") == 0) {
        length = (int)g_strlcpy(buffer, id, (gsize)size);
        if (length >= size) {
            length = 0;
        }
    }
    g_variant_unref(sources);
    return length;
}

int gesto_gnome_input_source(char *buffer, int size) {
    if (size <= 0) {
        return 0;
    }
    /* GLib ends the process on a missing schema or key, so both are looked up first. */
    GSettingsSchemaSource *source = g_settings_schema_source_get_default();
    if (source == NULL) {
        return 0;
    }
    GSettingsSchema *schema = g_settings_schema_source_lookup(source, SOURCES_SCHEMA, TRUE);
    if (schema == NULL) {
        return 0;
    }
    int length = 0;
    if (g_settings_schema_has_key(schema, "mru-sources") && g_settings_schema_has_key(schema, "sources")) {
        GSettings *settings = g_settings_new_full(schema, NULL, NULL);
        length = first_xkb_source(settings, "mru-sources", buffer, size);
        if (length == 0) {
            length = first_xkb_source(settings, "sources", buffer, size);
        }
        g_object_unref(settings);
    }
    g_settings_schema_unref(schema);
    return length;
}

#endif
