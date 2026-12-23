#include "CGestoGtk.h"

#if defined(__linux__)

#include <gtk/gtk.h>
#include <gio/gdesktopappinfo.h>

/*
 * The programs that can get an app profile (issue #347). Read only when the chooser opens; nothing is stored.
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
           g_app_info_get_executable(info), g_app_info_should_show(info) ? 1 : 0);
    }
    g_list_free_full(apps, g_object_unref);
}

#endif
