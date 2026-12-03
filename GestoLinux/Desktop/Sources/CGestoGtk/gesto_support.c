#include "CGestoGtk.h"

#if defined(__linux__)

#include <gtk/gtk.h>
#include <glib-unix.h>
#include <sys/wait.h>

/* Context of one callback registration; freed when GLib drops it. */
typedef struct {
    gesto_cb cb;
    gesto_int_cb int_cb;
    void *ctx;
    gesto_release release;
} gesto_closure;

static gesto_closure *closure_new(gesto_cb cb, gesto_int_cb int_cb, void *ctx, gesto_release release) {
    gesto_closure *closure = g_new0(gesto_closure, 1);
    closure->cb = cb;
    closure->int_cb = int_cb;
    closure->ctx = ctx;
    closure->release = release;
    return closure;
}

static void closure_free(gpointer data) {
    gesto_closure *closure = data;
    if (closure->release != NULL) {
        closure->release(closure->ctx);
    }
    g_free(closure);
}

static void closure_free_notify(gpointer data, GClosure *unused) {
    (void)unused;
    closure_free(data);
}

static GMainLoop *main_loop = NULL;

int gesto_init(void) {
    return gtk_init_check() ? 1 : 0;
}

void *gesto_application_new(const char *id) {
#if GLIB_CHECK_VERSION(2, 74, 0)
    return gtk_application_new(id, G_APPLICATION_DEFAULT_FLAGS);
#else
    return gtk_application_new(id, G_APPLICATION_FLAGS_NONE);
#endif
}

static void signal_trampoline(gpointer instance, gpointer data) {
    (void)instance;
    gesto_closure *closure = data;
    closure->cb(closure->ctx);
}

void gesto_signal_connect(void *instance, const char *signal, gesto_cb cb, void *ctx, gesto_release release) {
    g_signal_connect_data(instance, signal, G_CALLBACK(signal_trampoline),
                          closure_new(cb, NULL, ctx, release), closure_free_notify, 0);
}

static void switch_trampoline(GObject *object, GParamSpec *spec, gpointer data) {
    (void)spec;
    gesto_closure *closure = data;
    closure->int_cb(closure->ctx, gtk_switch_get_active(GTK_SWITCH(object)) ? 1 : 0);
}

void gesto_switch_connect_active(void *gtk_switch, gesto_int_cb cb, void *ctx, gesto_release release) {
    g_signal_connect_data(gtk_switch, "notify::active", G_CALLBACK(switch_trampoline),
                          closure_new(NULL, cb, ctx, release), closure_free_notify, 0);
}

void gesto_load_css(const char *css) {
    GtkCssProvider *provider = gtk_css_provider_new();
#if GTK_CHECK_VERSION(4, 12, 0)
    gtk_css_provider_load_from_string(provider, css);
#else
    gtk_css_provider_load_from_data(provider, css, -1);
#endif
    /* Not deprecated: GTK 4.10 deprecated GtkStyleContext but kept this function (moved to gtkstyleprovider.h). */
    gtk_style_context_add_provider_for_display(gdk_display_get_default(), GTK_STYLE_PROVIDER(provider),
                                               GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
    g_object_unref(provider);
}

static gboolean fd_trampoline(gint fd, GIOCondition condition, gpointer data) {
    (void)fd;
    gesto_closure *closure = data;
    if (condition & G_IO_IN) {
        closure->int_cb(closure->ctx, 1);
        return G_SOURCE_CONTINUE;
    }
    closure->int_cb(closure->ctx, 0);
    return G_SOURCE_REMOVE;
}

unsigned gesto_watch_fd(int fd, gesto_int_cb on_ready, void *ctx, gesto_release release) {
    return g_unix_fd_add_full(G_PRIORITY_DEFAULT, fd, G_IO_IN | G_IO_HUP | G_IO_ERR, fd_trampoline,
                              closure_new(NULL, on_ready, ctx, release), closure_free);
}

void gesto_source_remove(unsigned source_id) {
    if (source_id != 0) {
        g_source_remove(source_id);
    }
}

static gboolean timeout_trampoline(gpointer data) {
    gesto_closure *closure = data;
    closure->cb(closure->ctx);
    return G_SOURCE_REMOVE;
}

unsigned gesto_timeout_once(unsigned milliseconds, gesto_cb cb, void *ctx, gesto_release release) {
    return g_timeout_add_full(G_PRIORITY_DEFAULT, milliseconds, timeout_trampoline,
                              closure_new(cb, NULL, ctx, release), closure_free);
}

static void child_trampoline(GPid pid, gint status, gpointer data) {
    gesto_closure *closure = data;
    int code = WIFEXITED(status) ? WEXITSTATUS(status) : -1;
    g_spawn_close_pid(pid);
    if (closure->int_cb != NULL) {
        closure->int_cb(closure->ctx, code);
    }
}

int gesto_spawn_async(const char *const *argv, gesto_int_cb on_exit, void *ctx, gesto_release release) {
    GPid pid = 0;
    GError *error = NULL;
    gboolean started = g_spawn_async(NULL, (gchar **)argv, NULL,
                                     G_SPAWN_DO_NOT_REAP_CHILD | G_SPAWN_SEARCH_PATH,
                                     NULL, NULL, &pid, &error);
    if (!started) {
        g_clear_error(&error);
        if (release != NULL) {
            release(ctx);
        }
        return 0;
    }
    g_child_watch_add_full(G_PRIORITY_DEFAULT, pid, child_trampoline,
                           closure_new(NULL, on_exit, ctx, release), closure_free);
    return 1;
}

int gesto_spawn_with_stdin(const char *const *argv, int stdin_fd, gesto_int_cb on_exit, void *ctx, gesto_release release) {
    GPid pid = 0;
    GError *error = NULL;
    /* The socket becomes the child's standard input and output; every other descriptor stays closed in the child. */
    gint source_fds[2] = {stdin_fd, stdin_fd};
    gint target_fds[2] = {0, 1};
    gboolean started = g_spawn_async_with_pipes_and_fds(NULL, (const gchar *const *)argv, NULL,
                                                        G_SPAWN_DO_NOT_REAP_CHILD,
                                                        NULL, NULL, -1, -1, -1,
                                                        source_fds, target_fds, 2,
                                                        &pid, NULL, NULL, NULL, &error);
    if (!started) {
        g_clear_error(&error);
        if (release != NULL) {
            release(ctx);
        }
        return 0;
    }
    g_child_watch_add_full(G_PRIORITY_DEFAULT, pid, child_trampoline,
                           closure_new(NULL, on_exit, ctx, release), closure_free);
    return (int)pid;
}

void gesto_main_loop_run(void) {
    if (main_loop == NULL) {
        main_loop = g_main_loop_new(NULL, FALSE);
    }
    g_main_loop_run(main_loop);
}

void gesto_main_loop_quit(void) {
    if (main_loop != NULL) {
        g_main_loop_quit(main_loop);
    }
}

#endif
