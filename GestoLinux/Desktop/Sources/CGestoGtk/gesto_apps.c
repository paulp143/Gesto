#include "CGestoGtk.h"

#if defined(__linux__)

#include <gtk/gtk.h>
#include <gio/gdesktopappinfo.h>
#include <gdk/x11/gdkx.h>
#include <X11/Xatom.h>
#include <X11/Xlib.h>

/*
 * The programs and, under X11, the open windows that can get an app profile (issues #347, #348). Read only when the
 * chooser opens; nothing is stored. Of a window only WM_CLASS is read, never a title.
 */

void gesto_installed_apps(gesto_app_cb cb, void *context) {
    GList *apps = g_app_info_get_all();
    for (GList *item = apps; item != NULL; item = item->next) {
        GAppInfo *info = item->data;
        if (!G_IS_DESKTOP_APP_INFO(info)) {
            continue;
        }
        const char *id = g_app_info_get_id(info);
        const char *name = g_app_info_get_display_name(info);
        if (id == NULL || name == NULL) {
            continue;
        }
        cb(context, id, name, g_desktop_app_info_get_startup_wm_class(G_DESKTOP_APP_INFO(info)),
           g_app_info_get_executable(info), g_app_info_get_commandline(info), g_app_info_should_show(info) ? 1 : 0);
    }
    g_list_free_full(apps, g_object_unref);
}

/* The value of `property`, NULL if missing; free with XFree. */
static unsigned char *window_property(Display *display, Window window, Atom property, Atom type, unsigned long *items,
                                      int *format) {
    Atom actual = None;
    unsigned long remaining = 0;
    unsigned char *data = NULL;
    if (XGetWindowProperty(display, window, property, 0, 1024, False, type, &actual, format, items, &remaining, &data)
            != Success || actual != type) {
        if (data != NULL) {
            XFree(data);
        }
        return NULL;
    }
    return data;
}

int gesto_x11_open_windows(gesto_window_class_cb cb, void *context) {
    GdkDisplay *gdk = gdk_display_get_default();
    if (gdk == NULL || !GDK_IS_X11_DISPLAY(gdk)) {
        return 0;
    }
    Display *display = gdk_x11_display_get_xdisplay(gdk);
    Atom client_list = XInternAtom(display, "_NET_CLIENT_LIST", True);
    if (client_list == None) {
        return 0;
    }
    /* A window may close between the list and its class; that X error is ignored. */
    gdk_x11_display_error_trap_push(gdk);
    unsigned long count = 0;
    int format = 0;
    unsigned char *list = window_property(display, DefaultRootWindow(display), client_list, XA_WINDOW, &count, &format);
    if (list != NULL && format == 32) {
        /* Format 32 data comes as an array of long, also on 64 bit. */
        const Window *windows = (const Window *)list;
        for (unsigned long index = 0; index < count; index++) {
            unsigned long length = 0;
            int class_format = 0;
            unsigned char *name = window_property(display, windows[index], XA_WM_CLASS, XA_STRING, &length, &class_format);
            if (name != NULL) {
                if (class_format == 8) {
                    cb(context, name, (int)length);
                }
                XFree(name);
            }
        }
    }
    if (list != NULL) {
        XFree(list);
    }
    gdk_x11_display_error_trap_pop_ignored(gdk);
    return 1;
}

#endif
