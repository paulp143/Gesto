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
/* Text of an entry (valid for the duration of the call). */
typedef void (*gesto_text_cb)(void *context, const char *text);
/* A point in the widget's own pixels (issue #177). */
typedef void (*gesto_point_cb)(void *context, int x, int y);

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
/* Stops watching: removes the source `gesto_watch_fd` returned, which runs its `release`. Not for a source whose
 * `on_ready(ctx, 0)` already ran (that one is gone). Does not close the descriptor. */
void gesto_source_remove(unsigned source_id);
/* Calls `cb(ctx)` once after `milliseconds`. Returns the GLib source id. */
unsigned gesto_timeout_once(unsigned milliseconds, gesto_cb cb, void *ctx, gesto_release release);
/* Starts `argv` (NULL-terminated, searched in PATH); `on_exit(ctx, code)` with the exit code or -1. Returns 1 if started. */
int gesto_spawn_async(const char *const *argv, gesto_int_cb on_exit, void *ctx, gesto_release release);
/* Starts `argv` (NULL-terminated, absolute path) with `stdin_fd` as the child's standard input and output, so
 * both ends can talk over one socket. `on_exit(ctx, code)` gets the exit code, or -1 if a signal ended it.
 * Returns the pid, or 0 if it could not start (then `release` already ran). */
int gesto_spawn_with_stdin(const char *const *argv, int stdin_fd, gesto_int_cb on_exit, void *ctx, gesto_release release);
/* Runs the default GLib main loop until gesto_main_loop_quit(). */
void gesto_main_loop_run(void);
void gesto_main_loop_quit(void);

/*
 * Widgets for the settings window. Every widget is a plain `void *`, so Swift needs no GTK types and no
 * casts. A widget that is appended to a container belongs to it; the container frees it.
 */
void gesto_set_program_name(const char *name);
/* Runs the application until its last window closes. Returns the exit status. */
int gesto_application_run(void *application);
void *gesto_window_new(void *application, const char *title, int width, int height);
void gesto_window_set_child(void *window, void *child);
void gesto_window_present(void *window);

/* A window that sits on `parent` and blocks it until closed. */
void *gesto_dialog_window_new(void *parent, const char *title, int width, int height);
void gesto_window_close(void *window);

/* Calls `cb(ctx, active)` whenever the "is-active" property of a GtkWindow changes (1 = focused). */
void gesto_window_connect_active(void *window, gesto_int_cb cb, void *ctx, gesto_release release);
void *gesto_box_new(int vertical, int spacing);
void gesto_box_append(void *box, void *child);
void gesto_box_remove_all(void *box);
void *gesto_label_new(const char *text);
void gesto_label_set_text(void *label, const char *text);
void gesto_label_set_selectable(void *label, int selectable);
void gesto_label_set_wrap(void *label, int wrap);
void gesto_label_set_width_chars(void *label, int characters);
void *gesto_separator_new(void);
/* Adds a CSS class such as "title-4", "heading" or "dim-label". */
void gesto_widget_add_class(void *widget, const char *name);
void gesto_widget_set_margins(void *widget, int margin);
void gesto_widget_set_hexpand(void *widget, int expand);
void gesto_widget_set_visible(void *widget, int visible);
void gesto_widget_set_sensitive(void *widget, int sensitive);
/* Also the accessible label, for buttons that show only a symbol. */
void gesto_widget_set_tooltip(void *widget, const char *text);
/* A collapsed section with `title` that shows `child` when opened. */
void *gesto_expander_new(const char *title, void *child);
void *gesto_switch_new(void);
void gesto_switch_set_active(void *gtk_switch, int active);
void *gesto_spin_new(int minimum, int maximum);
void gesto_spin_set_value(void *spin, int value);
void gesto_spin_connect_changed(void *spin, gesto_int_cb cb, void *ctx, gesto_release release);
void *gesto_button_new(const char *label);
void gesto_button_set_label(void *button, const char *label);
/* A flat button that opens `uri` in the browser when clicked (GtkLinkButton). */
void *gesto_link_button_new(const char *uri, const char *label);
void gesto_link_button_set_uri(void *button, const char *uri);
void gesto_button_connect_clicked(void *button, gesto_cb cb, void *ctx, gesto_release release);
/* A progress bar without text. There is no timer: the caller sets the fraction when the value changes. */
void *gesto_progress_new(void);
/* 0 to 1 sets the bar; below 0 pulses it once (an unknown total), so the bar moves only when the caller reports. */
void gesto_progress_set_fraction(void *bar, double fraction);
void *gesto_notebook_new(void);
void gesto_notebook_insert(void *notebook, void *page, const char *title, int position);
void gesto_notebook_select(void *notebook, int position);
void *gesto_scrolled_new(void *child);

/*
 * Widgets of the "Darstellung" tab and the gesture search (issue #177). GTK 4.6 is the baseline; where a newer
 * API replaces a deprecated one, GTK_CHECK_VERSION selects it at compile time instead of silencing a warning.
 */
/* Horizontal scale without a drawn value. Marks sit below it. `changed` gets the integer value. */
void *gesto_scale_new(int minimum, int maximum);
void gesto_scale_add_mark(void *scale, int value, const char *label);
void gesto_scale_set_value(void *scale, int value);
void gesto_scale_connect_changed(void *scale, gesto_int_cb cb, void *ctx, gesto_release release);
int gesto_scale_get_value(void *scale);
/* Called once the value has not changed for `delay_ms` (the end of a drag or of a key repeat), so a setting
   is written once and not for every step. Only the settings window uses it; the timer runs only while the
   user moves the scale. */
void gesto_scale_connect_settled(void *scale, unsigned delay_ms, gesto_int_cb cb, void *ctx, gesto_release release);
/* Drop-down over `count` strings. `selected` gets the index. */
void *gesto_dropdown_new(const char *const *items, int count);
void gesto_dropdown_set_selected(void *dropdown, int index);
void gesto_dropdown_connect_selected(void *dropdown, gesto_int_cb cb, void *ctx, gesto_release release);
/* Colour button without opacity. `changed` gets 0xRRGGBB. */
void *gesto_color_button_new(void);
void gesto_color_button_set_rgb(void *button, unsigned rgb);
void gesto_color_button_connect_changed(void *button, gesto_int_cb cb, void *ctx, gesto_release release);
/* Text entry with a search icon and a placeholder (a GtkSearchEntry has no placeholder before GTK 4.10).
   `changed` gets the whole text after every edit. */
void *gesto_search_entry_new(const char *placeholder);
void gesto_search_entry_connect_changed(void *entry, gesto_text_cb cb, void *ctx, gesto_release release);
/* Plain single-line text field with a placeholder, for dialogs. `get_text` is owned by the entry and valid until the
   text changes; copy it at once. */
void *gesto_entry_new(const char *placeholder);
/* Enter in an entry made by `gesto_entry_new` presses `button`, the default button of `window`. */
void gesto_window_set_default_button(void *window, void *button);

/* The trigger recorder (issue #282). kind 0 button (code = GDK button), 1 key (code = X hardware keycode, label =
 * name of the key), 2 modifiers changed. modifiers: 1 shift, 2 control, 4 alt, 8 super, 16 AltGr held. The recorder sees the
 * window's events in the capture phase; handled key events stop there, a plain left click is passed on. */
typedef void (*gesto_trigger_cb)(void *context, int kind, unsigned code, unsigned modifiers, const char *label);
void *gesto_trigger_capture_start(void *window, gesto_trigger_cb cb, void *context, gesto_release release);
void gesto_trigger_capture_stop(void *token);
/* One line, cut with "…" at the end when it does not fit; the full text as tooltip. For long URLs in lists. */
void gesto_label_set_single_line(void *label);
const char *gesto_entry_get_text(void *entry);
void gesto_entry_set_text(void *entry, const char *text);
/* Mini screen with a draggable placeholder box. The box is given in the widget's pixels; dragging draws it
   locally and calls `drop` with its new top-left corner when the drag ends. */
void *gesto_position_preview_new(int width, int height);
void gesto_position_preview_set_box(void *preview, int x, int y, int width, int height, int at_pointer);
void gesto_position_preview_connect_drop(void *preview, gesto_point_cb cb, void *ctx, gesto_release release);

/* The drawing area of the gesture dialog (issue #343). `phase` 0 begin, 1 move, 2 end, 3 cancel; x and y in the
   widget's pixels. Every mouse button draws. The area shows the stroke; `release(ctx)` runs when it is destroyed. */
typedef void (*gesto_stroke_cb)(void *context, int phase, double x, double y);
void *gesto_stroke_area_new(int width, int height, int line_width, unsigned rgb);
void gesto_stroke_area_connect(void *area, gesto_stroke_cb cb, void *ctx, gesto_release release);

/* The keyboard layout for a recorded combination (issue #345): the length written, 0 if unknown. The first is the
   bytes of _XKB_RULES_NAMES (X11), the second the active xkb input source of GNOME, such as "de+nodeadkeys". */
int gesto_x11_layout_rules(unsigned char *buffer, int size);
int gesto_gnome_input_source(char *buffer, int size);

/* The installed programs (issue #347), synchronously; the strings are valid during the call only, `wm_class`,
   `executable` and `command_line` may be NULL. `shown` is 0 for entries the desktop hides. */
typedef void (*gesto_app_cb)(void *context, const char *desktop_id, const char *name, const char *wm_class,
                             const char *executable, const char *command_line, int shown);
void gesto_installed_apps(gesto_app_cb cb, void *context);

/* The WM_CLASS bytes of every open window (issue #348), no titles. 0 without X11. */
typedef void (*gesto_window_class_cb)(void *context, const unsigned char *bytes, int length);
int gesto_x11_open_windows(gesto_window_class_cb cb, void *context);

/*
 * Overlay (X11 only): the HUD and the help bar, placed by the daemon's settings. Both windows
 * are override-redirect, never take the keyboard focus and let clicks pass through.
 */
/* 1 if GDK uses the X11 backend (overlay available), else 0. Call once after gesto_init(). */
int gesto_overlay_init(void);
/* Placement is computed in Swift (OverlayPlacement, issue #177): these functions measure, show at a given
   place and hide. All coordinates are X11 device pixels. */
/* The pointer position; 0 if it is on another X screen. */
int gesto_overlay_pointer(int *x, int *y);
/* Work area (panels excluded) and scale factor of the monitor containing (x, y), chosen by its geometry;
   the first monitor is the fallback. */
void gesto_overlay_workarea(int x, int y, int *out_x, int *out_y, int *out_width, int *out_height, int *out_scale);
/* Sets the HUD content and returns its natural size; does not show the window. */
void gesto_hud_set_content(const char *arrows, const char *label, int *width, int *height);
/* Shows the HUD at (x, y) with the given size and cancels a pending hide. */
void gesto_hud_show_at(int x, int y, int width, int height);
void gesto_hud_hide(void);
/* Hides the HUD after the given milliseconds (one timer, replaced by the next call). */
void gesto_hud_hide_after(unsigned milliseconds);
/* Sets the help bar content and returns its natural size; hides the window and does not show it. */
void gesto_help_bar_set_content(const char *title, const char *const *arrows, const char *const *labels, int count, int *width, int *height);
/* Shows the help bar at (x, y) and hides it after the given seconds. */
void gesto_help_bar_show_at(int x, int y, int width, int height, unsigned seconds);
void gesto_help_bar_hide(void);

/*
 * Trail (issues #177, #350, gesto_trail.c): an override-redirect 32-bit ARGB window over one monitor with an empty
 * input shape, so clicks pass through. Swift keeps the points and says what to paint; there is no GTK frame clock,
 * no animation and no timer. It needs a compositing manager; without one the trail stays off. Coordinates are
 * logical pixels relative to the monitor of the stroke, unless said otherwise.
 */
/* 1 if GDK uses X11 and the XShape extension and a 32-bit TrueColor visual exist, else 0. Call after
   gesto_init(). */
int gesto_trail_init(void);
/* Width in logical pixels (scaled per monitor), colour 0xRRGGBB, opacity in per mille. */
void gesto_trail_set_style(int width, unsigned rgb, int alpha_permille);
/* Prepares a stroke starting at (x, y) in device pixels: picks the monitor containing it by its geometry and checks
   for a compositing manager (_NET_WM_CM_S<n>). Gives the start in logical pixels. Hides a trail that is still shown.
   Does not map the window. */
void gesto_trail_begin(int x, int y, double *start_x, double *start_y);
/* Maps the window above all others. No-op without a compositing manager. */
void gesto_trail_show(void);
/* The pointer in logical pixels; 0 unless the window is shown. */
int gesto_trail_pointer(double *x, double *y);
/* Paints `runs` polylines in the given area, clearing it first if `replaces`. `xy` holds all points one after the
   other, `run_lengths` the number of points of each run; `arrow_xy` is tip, left and right corner or NULL;
   `glow_radius` 0 for none. No-op unless shown. */
void gesto_trail_paint(int x, int y, int width, int height, int replaces, const double *xy, const int *run_lengths,
                       int runs, const double *arrow_xy, double glow_radius);
/* Clears what was drawn and unmaps the window. No-op unless shown. */
void gesto_trail_hide(void);
/* 1 if the last gesto_trail_begin found a compositing manager. */
int gesto_trail_has_compositor(void);

/*
 * Search menu (issue #230, gesto_search.c; X11 only): the selected text, a popover at the pointer and the two ways to
 * act on a row. Nothing here reads the CLIPBOARD: only the PRIMARY selection (what is highlighted) is read, and the text
 * is handed to the callback for the duration of the call only.
 */
/* `length` is the number of bytes in `bytes` (at most the requested maximum), or -1 if there is no text: no
   selection, no owner, an error or the timeout. `truncated` is 1 if more text was available than the maximum. */
typedef void (*gesto_bytes_cb)(void *context, const unsigned char *bytes, int length, int truncated);
/* Reads the PRIMARY selection as UTF-8 text, asynchronously: at most `max_bytes` bytes within `timeout_ms`. Calls
   `done` once, unless the read was cancelled (then never). A new read cancels the one still running; `release(ctx)`
   runs when the read is over. */
void gesto_primary_read(int max_bytes, unsigned timeout_ms, gesto_bytes_cb done, void *ctx, gesto_release release);
/* Cancels a running read without calling `done`. */
void gesto_primary_read_cancel(void);
/* 1 if GDK uses X11 and the menu can be shown, else 0. Call once after gesto_init(). */
int gesto_search_menu_init(void);
/* Shows a popover with one flat row per title at the pointer. A row only counts after a button press inside the menu
   (so a click that started before the menu appeared, or a key press, never chooses anything): then a click on a row
   calls `choose(ctx, index)`, then `closed(ctx)`. Closing without a choice (a press outside the menu, Esc,
   gesto_search_menu_close) calls only `closed(ctx)`. `closed` runs exactly once; `release(ctx)` runs after it.
   The anchor window is unmapped, from an idle, only after the popover is destroyed, so nothing lies at (0,0) outside
   the menu. Returns 0 if the menu could not be shown (no pointer, no titles); `release` already ran then. A menu that
   is still open is closed first. */
int gesto_search_menu_show(const char *const *titles, int count, gesto_int_cb choose, gesto_cb closed, void *ctx, gesto_release release);
/* Closes the menu if it is open (calls `closed`). */
void gesto_search_menu_close(void);
/* Shows the function menu (issue #318): like gesto_search_menu_show, with an optional GTK icon name per row ("" or a
   name the icon theme lacks shows no icon) and an optional dimmed shortcut label per row ("" for none). It shares the
   one open menu with the search menu: gesto_search_menu_close closes it, and showing either menu closes the other. */
int gesto_function_menu_show(const char *const *titles, const char *const *icons, const char *const *labels, int count,
                             gesto_int_cb choose, gesto_cb closed, void *ctx, gesto_release release);
/* Opens a web search URL in the default browser, with the X server time so the browser takes the focus. Only
   "https://" and "http://" are accepted; returns 0 for anything else (then `failed` is not called and `release`
   runs at once), 1 if the launch was handed to GIO. GIO reports a failed launch later: then `failed` runs once.
   `release` runs once in every case. */
int gesto_open_web_uri(const char *uri, gesto_cb failed, void *ctx, gesto_release release);
/* Starts a new Files (Nautilus) window with startup notification; 1 if it was started, else 0. */
int gesto_open_files_window(const char *display_name);

/*
 * Gesto's GNOME Shell extension in the settings window (gesto_shell_settings.c): the extension lists of
 * `org.gnome.shell` and what the running shell says over D-Bus.
 */
/* 1 if the schema of GNOME Shell and the three extension keys exist; nothing below ends the process without them. */
int gesto_shell_settings_available(void);
/* The list of `key` ("enabled-extensions" or "disabled-extensions"), NULL-terminated, or NULL without the schema.
   Free it with gesto_shell_free_list. */
char **gesto_shell_get_list(const char *key);
void gesto_shell_free_list(char **list);
/* 1 if the NULL-terminated list was written; 0 without the schema or for a locked key. */
int gesto_shell_set_list(const char *key, const char *const *values);
/* 1 if "disable-user-extensions" is set. */
int gesto_shell_user_extensions_disabled(void);
/* `shell_version` is NULL if it could not be read. `answered` is 0 without an answer about the extension, `known` is
   0 for an empty one (the shell does not know it). `state` is the shell's number, `version_name` the loaded version or
   NULL. The strings are valid during the call only. */
typedef void (*gesto_shell_answer_cb)(void *context, const char *shell_version, int answered, int known, int state,
                                      const char *version_name);
/* Asks asynchronously, each call with `timeout_ms`. Calls `done` once, unless cancelled (then never); `release` runs
   when the query is over. A new query cancels the running one. */
void gesto_shell_query(const char *uuid, unsigned timeout_ms, gesto_shell_answer_cb done, void *ctx,
                       gesto_release release);
void gesto_shell_query_cancel(void);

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
/* Texts of the tray icon and its menu (issue #265). Copies every string; call once before gesto_tray_start.
   The shim holds no UI text of its own: until this is called, the labels are empty. */
void gesto_tray_set_texts(const char *settings, const char *pause, const char *resume, const char *quit,
                          const char *tooltip_active, const char *tooltip_paused);
/* `attention` NULL = none; otherwise the icon asks for attention and the tooltip says why. */
void gesto_tray_set_state(int paused, const char *attention);
/* The tray entry that points at an update (opens the settings window); NULL hides it. */
void gesto_tray_set_update(const char *label);
/* A desktop notification (org.freedesktop.Notifications), sent asynchronously; failures are ignored. */
void gesto_notify(const char *summary, const char *body);

/*
 * The accessibility services of the account (issue #336): `IsEnabled` of `org.a11y.Status` on the session bus.
 * Only that value is set; the one for a screen reader is only read, never set. The calls wait up to 3 seconds and are
 * made only in the settings window: on a click, and once when the tab opens with the switch on.
 */
/* 1 on, 0 off, -1 if the bus does not answer. */
int gesto_a11y_status_get(void);
/* 1 if the value was set. */
int gesto_a11y_status_set(int enabled);
/* Whether a screen reader runs: 1 yes, 0 no, -1 if the bus does not answer. Only read, never set. */
int gesto_a11y_status_screen_reader_get(void);

/*
 * The page of a browser over the accessibility bus (AT-SPI), with GDBus (issue #336). Nothing happens before
 * `gesto_atspi_open`, which the agent calls only while the daemon asks for the page. The `Text` interface is never
 * used (normal entries return their content through it), and no answer is stored or logged here.
 */
enum {
    GESTO_ATSPI_CHILDREN = 0,     /* strings: bus and path of every child, one after the other; `count` is their number */
    GESTO_ATSPI_ROLE_NAME = 1,    /* strings[0]: the role name */
    GESTO_ATSPI_STATE = 2,        /* number: the state bits, bit n = state n of the first 64 */
    GESTO_ATSPI_DOCUMENT_URI = 3, /* strings[0]: the attribute "URI" of the document, empty if there is none */
    GESTO_ATSPI_RELATIONS = 4     /* only to wake the tree of an app; no answer data */
};
/* `ok` 0: the call failed, timed out or was refused; the other values are then empty. `strings` is valid for the
   duration of the call only. */
typedef void (*gesto_atspi_reply_cb)(void *context, int ok, unsigned long long number, unsigned count,
                                     const char *const *strings);
/* Connects to the accessibility bus and subscribes to the events that can change the visible page (a tab or a list
   selection changed, a title changed, a document finished loading, a window became active). `connected(ctx, 1)` once it is ready (the
   registry answered all five RegisterEvent calls and accepted them), `connected(ctx, 2)` if it answered but refused
   or failed some (the connection works, only events are missing), `connected(ctx, 0)` if there is no connection.
   `event(ctx, GESTO_ATSPI_EVENT)` for each of those events, `event(ctx, GESTO_ATSPI_LOST)` once if the connection ends
   by itself, and `event(ctx, GESTO_ATSPI_EVENTS_COMPLETE)` when `gesto_atspi_register_missing` got the missing events
   registered, on the main loop. Both releases run once. The handle is valid until `gesto_atspi_close`. */
/* GESTO_ATSPI_NAME_EVENT: an event that only reports a new title (PropertyChange of "accessible-name"), told by the
   name of the signal alone; GESTO_ATSPI_EVENT: any of the other four. */
enum {
    GESTO_ATSPI_EVENT = 0,
    GESTO_ATSPI_LOST = 1,
    GESTO_ATSPI_EVENTS_COMPLETE = 2,
    GESTO_ATSPI_NAME_EVENT = 3
};
/* Asks the registry again for the events whose registration failed; nothing if none failed or a try is under way. */
void gesto_atspi_register_missing(void *handle);
/* From now on only the events whose sender is the bus name `bus` (the browser of the page) are reported; the others
   are dropped unread. `NULL` reports all. Events carry no text of the page and are never looked at. */
void gesto_atspi_set_event_sender(void *handle, const char *bus);
/* Bit n (0 to 4) is set while the registration of event n is missing. Only for the diagnostic code of the test
   switch: it says nothing about any page. */
int gesto_atspi_failed_events(void *handle);
void *gesto_atspi_open(gesto_int_cb connected, void *connected_ctx, gesto_release connected_release,
                       gesto_int_cb event, void *event_ctx, gesto_release event_release);
/* Cancels every call, ends the subscriptions and the connection. A callback that was not called yet never is. */
void gesto_atspi_close(void *handle);
/* One asynchronous call about the object `bus` / `path` (a bus name and an object path of the accessibility bus).
   After `timeout_ms` without an answer the call fails (`ok` 0); 0 or less takes the default of 300 ms. `callback` runs
   at most once, on the main loop; `release(ctx)` runs exactly once. */
void gesto_atspi_call(void *handle, int kind, const char *bus, const char *path, int timeout_ms,
                      gesto_atspi_reply_cb callback, void *ctx, gesto_release release);

#endif

#endif
