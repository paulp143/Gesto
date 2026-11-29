#ifndef CGESTOGTK_H
#define CGESTOGTK_H

/*
 * Plain C wrapper around GTK 4 for the Linux desktop processes (issue #172). Only C types and void
 * pointers cross into Swift, so Swift never sees GTK headers, deprecations or varargs. Callbacks carry
 * an opaque context and a release function that runs when GLib drops the callback.
 *
 * The content exists on Linux only, so the module is empty on macOS and the package still builds there.
 */
#if defined(__linux__)

typedef void (*gesto_cb)(void *context);
typedef void (*gesto_int_cb)(void *context, int value);
typedef void (*gesto_release)(void *context);

/* Initializes GTK; 1 on success, 0 without a usable display (gtk_init would end the process).
   Environment variables such as GSK_RENDERER must be set before. */
int gesto_init(void);
/* A GtkApplication with flags that are valid on GLib 2.72 and newer. */
void *gesto_application_new(const char *id);
/* Connects `signal` of a GObject; `release(ctx)` runs when the handler is disconnected. */
void gesto_signal_connect(void *instance, const char *signal, gesto_cb cb, void *ctx, gesto_release release);
/* Calls `cb(ctx, active)` whenever the "active" property of a GtkSwitch changes. */
void gesto_switch_connect_active(void *gtk_switch, gesto_int_cb cb, void *ctx, gesto_release release);
/* Loads application-wide CSS for the default display. */
void gesto_load_css(const char *css);
/* Watches `fd`: `on_ready(ctx, 1)` when readable, `on_ready(ctx, 0)` once on hangup or error (then removed). */
unsigned gesto_watch_fd(int fd, gesto_int_cb on_ready, void *ctx, gesto_release release);
/* Calls `cb(ctx)` once after `milliseconds`. Returns the GLib source id. */
unsigned gesto_timeout_once(unsigned milliseconds, gesto_cb cb, void *ctx, gesto_release release);
/* Starts `argv` (NULL-terminated, searched in PATH); `on_exit(ctx, code)` with the exit code or -1. Returns 1 if started. */
int gesto_spawn_async(const char *const *argv, gesto_int_cb on_exit, void *ctx, gesto_release release);
/* Runs the default GLib main loop until gesto_main_loop_quit(). */
void gesto_main_loop_run(void);
void gesto_main_loop_quit(void);

/*
 * Overlay (X11 only): the HUD near the pointer and the help bar at the bottom of the screen. Both windows
 * are override-redirect, never take the keyboard focus and let clicks pass through.
 */
/* 1 if GDK uses the X11 backend (overlay available), else 0. Call once after gesto_init(). */
int gesto_overlay_init(void);
void gesto_hud_show(void);
void gesto_hud_update(const char *arrows, const char *label);
void gesto_hud_hide(void);
void gesto_hud_text(const char *text, unsigned milliseconds);
void gesto_help_bar_show(const char *title, const char *const *arrows, const char *const *labels, int count, unsigned seconds);
void gesto_help_bar_hide(void);

/*
 * Tray icon and notifications over D-Bus on the session bus (GDBus, which ships with GLib).
 * The icon is a StatusNotifierItem with a small dbusmenu; hosts are the KDE tray and the GNOME
 * "AppIndicator" extension.
 */
typedef struct {
    void *context;
    gesto_cb open_settings;
    gesto_cb toggle_pause;
    gesto_cb quit;
} gesto_tray_callbacks;
/* Publishes the icon and registers it with the StatusNotifierWatcher, now and whenever a watcher appears
   later. Returns 1 if a watcher exists right now, 0 if not (the icon shows up once one starts). */
int gesto_tray_start(const gesto_tray_callbacks *callbacks);
/* `attention` NULL = none; otherwise the icon asks for attention and the tooltip says why. */
void gesto_tray_set_state(int paused, const char *attention);
/* A desktop notification (org.freedesktop.Notifications), sent asynchronously; failures are ignored. */
void gesto_notify(const char *summary, const char *body);

#endif

#endif
