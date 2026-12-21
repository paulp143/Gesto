#include "CGestoGtk.h"

#if defined(__linux__)

#include <gtk/gtk.h>
#include <gdk/x11/gdkx.h>
#include <X11/Xlib.h>
#include <string.h>

/*
 * Search menu for X11 (issue #230): reads the PRIMARY selection, shows a popover at the pointer and opens a web
 * search or a Files window.
 *
 * Privacy: only the PRIMARY selection (the highlighted text) is read, never the CLIPBOARD (what was copied), and
 * the text only passes through `gesto_bytes_cb`; nothing here stores, logs or prints it. `GtkPopover` needs a
 * parent widget, so a 1x1 transparent anchor window with an empty input region sits at (0,0), mapped only while
 * the menu is open. The anchor is override-redirect like the other overlays, so the window manager never
 * manages it and it never takes the focus; the popover (a popup surface with an autohide grab) closes on a
 * click outside and on Esc.
 *
 * Web search is the one place in the Linux layer that opens a URI (`GtkProcessRulesTests` pins that down): only
 * http and https URLs are accepted, so the menu cannot be turned into an opener for other schemes.
 */

/* ---- PRIMARY selection ---- */

typedef struct {
    gint refs;
    gesto_bytes_cb done;
    gesto_release release;
    void *ctx;
    GdkClipboard *clipboard;
    GCancellable *cancellable;
    GInputStream *stream;
    guchar *buffer;
    gsize maximum;
    guint timeout_id;
    gboolean finished;
} primary_read;

static primary_read *current_read = NULL;

static void primary_read_unref(primary_read *read) {
    if (--read->refs > 0) {
        return;
    }
    if (read->release != NULL) {
        read->release(read->ctx);
    }
    g_clear_object(&read->stream);
    g_clear_object(&read->cancellable);
    g_free(read->buffer);
    g_free(read);
}

/* Ends the read once: stops the timer, forgets it as the current read and optionally reports. `length` < 0 means
   no text. */
static void primary_read_finish(primary_read *read, gboolean report, int length, int truncated) {
    if (read->finished) {
        return;
    }
    read->finished = TRUE;
    if (read->timeout_id != 0) {
        guint id = read->timeout_id;
        read->timeout_id = 0;
        g_source_remove(id);
    }
    gboolean owned = current_read == read;
    if (owned) {
        current_read = NULL;
    }
    if (report && read->done != NULL) {
        read->done(read->ctx, length >= 0 ? read->buffer : NULL, length, truncated);
    }
    g_cancellable_cancel(read->cancellable);
    g_clear_object(&read->stream);
    if (owned) {
        /* The reference `current_read` held; the pending operations hold their own. */
        primary_read_unref(read);
    }
}

static gboolean primary_read_timeout(gpointer data) {
    primary_read *read = data;
    read->timeout_id = 0;
    primary_read_finish(read, TRUE, -1, 0);
    return G_SOURCE_REMOVE;
}

static void primary_read_timeout_destroy(gpointer data) {
    primary_read_unref(data);
}

static void primary_read_all_ready(GObject *source, GAsyncResult *result, gpointer data) {
    primary_read *read = data;
    if (!read->finished) {
        GError *error = NULL;
        gsize count = 0;
        gboolean ok = g_input_stream_read_all_finish(G_INPUT_STREAM(source), result, &count, &error);
        g_clear_error(&error);
        if (ok && count > 0) {
            gboolean truncated = count > read->maximum;
            primary_read_finish(read, TRUE, (int)(truncated ? read->maximum : count), truncated ? 1 : 0);
        } else {
            primary_read_finish(read, TRUE, -1, 0);
        }
    }
    primary_read_unref(read);
}

static void primary_read_ready(GObject *source, GAsyncResult *result, gpointer data) {
    primary_read *read = data;
    GError *error = NULL;
    GInputStream *stream = gdk_clipboard_read_finish(GDK_CLIPBOARD(source), result, NULL, &error);
    g_clear_error(&error);
    if (stream == NULL) {
        primary_read_finish(read, TRUE, -1, 0);
        primary_read_unref(read);
        return;
    }
    if (read->finished) {
        g_object_unref(stream);
        primary_read_unref(read);
        return;
    }
    read->stream = stream;
    /* One byte more than the maximum tells a cut text from one that fits exactly. */
    read->buffer = g_malloc(read->maximum + 1);
    read->refs++;
    g_input_stream_read_all_async(stream, read->buffer, read->maximum + 1, G_PRIORITY_DEFAULT, read->cancellable,
                                  primary_read_all_ready, read);
    primary_read_unref(read);
}

void gesto_primary_read_cancel(void) {
    if (current_read != NULL) {
        primary_read_finish(current_read, FALSE, -1, 0);
    }
}

void gesto_primary_read(int max_bytes, unsigned timeout_ms, gesto_bytes_cb done, void *ctx, gesto_release release) {
    gesto_primary_read_cancel();
    GdkDisplay *display = gdk_display_get_default();
    primary_read *read = g_new0(primary_read, 1);
    read->refs = 1; /* owned by `current_read` until the read finishes */
    read->done = done;
    read->release = release;
    read->ctx = ctx;
    read->maximum = max_bytes > 0 ? (gsize)max_bytes : 0;
    read->cancellable = g_cancellable_new();
    if (display == NULL || read->maximum == 0) {
        read->finished = TRUE;
        if (done != NULL) {
            done(ctx, NULL, -1, 0);
        }
        primary_read_unref(read);
        return;
    }
    read->clipboard = gdk_display_get_primary_clipboard(display);
    current_read = read;
    read->refs++; /* the timer */
    read->timeout_id = g_timeout_add_full(G_PRIORITY_DEFAULT, timeout_ms, primary_read_timeout, read,
                                          primary_read_timeout_destroy);
    static const char *mime_types[] = { "text/plain;charset=utf-8", NULL };
    read->refs++; /* the pending read */
    gdk_clipboard_read_async(read->clipboard, mime_types, G_PRIORITY_DEFAULT, read->cancellable,
                             primary_read_ready, read);
}

/* ---- Popover ---- */

typedef struct {
    GtkWidget *popover;
    gesto_int_cb choose;
    gesto_cb closed;
    gesto_release release;
    void *ctx;
    int chosen;
    gboolean finished;
    /* Set by a button press inside the menu after it opened. A row only counts with it, so a click that started
       before the menu appeared (its release landing on a row) or a stray key never chooses anything. */
    gboolean armed;
} menu_state;

static GtkWidget *anchor_window = NULL;
static GtkWidget *anchor_box = NULL;
static menu_state *active_menu = NULL;

static const char *search_css =
    "window.gesto-search-anchor { background: transparent; }"
    "popover.gesto-search-menu contents { padding: 4px; }"
    "popover.gesto-search-menu button { padding: 6px 12px; }"
    "popover.gesto-search-menu .gesto-menu-accel { opacity: 0.55; margin-left: 24px; }";

static Display *search_display(void) {
    return gdk_x11_display_get_xdisplay(gdk_display_get_default());
}

int gesto_search_menu_init(void) {
    if (anchor_window != NULL) {
        return 1;
    }
    GdkDisplay *display = gdk_display_get_default();
    if (display == NULL || !GDK_IS_X11_DISPLAY(display)) {
        return 0;
    }
    gesto_load_css(search_css);
    GtkWidget *window = gtk_window_new();
    gtk_window_set_decorated(GTK_WINDOW(window), FALSE);
    gtk_window_set_resizable(GTK_WINDOW(window), FALSE);
    gtk_window_set_default_size(GTK_WINDOW(window), 1, 1);
    gtk_widget_add_css_class(window, "gesto-search-anchor");
    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    gtk_widget_set_size_request(box, 1, 1);
    gtk_window_set_child(GTK_WINDOW(window), box);
    /* Same recipe as the HUD (gesto_overlay.c): realize, then override-redirect and no focus. */
    gtk_widget_realize(window);
    GdkSurface *surface = gtk_native_get_surface(GTK_NATIVE(window));
    Display *x_display = search_display();
    Window xid = gdk_x11_surface_get_xid(surface);
    XSetWindowAttributes attributes;
    attributes.override_redirect = True;
    XChangeWindowAttributes(x_display, xid, CWOverrideRedirect, &attributes);
    XWMHints *hints = XAllocWMHints();
    if (hints != NULL) {
        hints->flags = InputHint;
        hints->input = False;
        XSetWMHints(x_display, xid, hints);
        XFree(hints);
    }
    /* Never moved after this: the popover is placed relative to the root through the pointer position. */
    XMoveWindow(x_display, xid, 0, 0);
    /* An empty input region lets clicks pass through the anchor. */
    cairo_region_t *empty = cairo_region_create();
    gdk_surface_set_input_region(surface, empty);
    cairo_region_destroy(empty);
    anchor_window = window;
    anchor_box = box;
    /* The popover asks its window for the focus widget when it opens; give the anchor one so it is never NULL. */
    gtk_widget_set_focusable(box, TRUE);
    gtk_window_set_focus(GTK_WINDOW(window), box);
    return 1;
}

static gboolean menu_destroy_idle(gpointer data) {
    menu_state *state = data;
    gtk_widget_unparent(state->popover);
    /* Unmapped only after the popover is gone, so GTK never handles a popup whose parent surface vanished; a menu
       opened in the meantime keeps the anchor. */
    if (active_menu == NULL) {
        gtk_widget_set_visible(anchor_window, FALSE);
    }
    if (state->release != NULL) {
        state->release(state->ctx);
    }
    g_free(state);
    return G_SOURCE_REMOVE;
}

/* Reports the end of the menu exactly once: the choice (if any), then `closed`. The widgets are destroyed and the
   anchor unmapped from an idle, never from inside their own signal, so nothing lies at (0,0) outside the menu. */
static void menu_finish(menu_state *state) {
    if (state->finished) {
        return;
    }
    state->finished = TRUE;
    if (active_menu == state) {
        active_menu = NULL;
    }
    if (state->chosen >= 0 && state->choose != NULL) {
        state->choose(state->ctx, state->chosen);
    }
    if (state->closed != NULL) {
        state->closed(state->ctx);
    }
    g_idle_add(menu_destroy_idle, state);
}

static void menu_closed(GtkPopover *popover, gpointer data) {
    (void)popover;
    menu_finish(data);
}

static void menu_pressed(GtkGestureClick *gesture, int presses, double x, double y, gpointer data) {
    (void)gesture;
    (void)presses;
    (void)x;
    (void)y;
    ((menu_state *)data)->armed = TRUE;
}

/* A press that GTK hands to the popover itself (it holds the grab) but that lies outside the rows: close the menu.
   GTK 4.6 does not close an autohide popover on such a press when its parent is the unfocused anchor. */
static void menu_outside_pressed(GtkGestureClick *gesture, int presses, double x, double y, gpointer data) {
    (void)presses;
    menu_state *state = data;
    GtkWidget *content = gtk_popover_get_child(GTK_POPOVER(state->popover));
    graphene_point_t point = GRAPHENE_POINT_INIT((float)x, (float)y);
    graphene_point_t inner;
    if (content != NULL && gtk_widget_compute_point(state->popover, content, &point, &inner) &&
        gtk_widget_contains(content, inner.x, inner.y)) {
        return;
    }
    gtk_gesture_set_state(GTK_GESTURE(gesture), GTK_EVENT_SEQUENCE_CLAIMED);
    gesto_search_menu_close();
}

static void menu_row_clicked(GtkButton *button, gpointer data) {
    menu_state *state = data;
    if (state->finished || state->chosen >= 0 || !state->armed) {
        return;
    }
    state->chosen = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(button), "gesto-row"));
    gtk_popover_popdown(GTK_POPOVER(state->popover));
    /* `closed` normally arrives from popdown; this covers a popover that was already hidden. */
    menu_finish(state);
}

void gesto_search_menu_close(void) {
    if (active_menu != NULL) {
        menu_state *state = active_menu;
        gtk_popover_popdown(GTK_POPOVER(state->popover));
        menu_finish(state);
    }
}

/* Pointer position in X11 device pixels; FALSE if the pointer is on another screen. Queried here rather than through
   gesto_overlay_pointer, which answers only once the HUD overlays exist: the menu must not depend on them. */
static gboolean search_pointer(int *x, int *y) {
    Display *display = search_display();
    Window root_return, child_return;
    int window_x, window_y;
    unsigned int mask;
    return XQueryPointer(display, DefaultRootWindow(display), &root_return, &child_return, x, y, &window_x,
                         &window_y, &mask);
}

/* One popover for both menus (issues #230, #318): `icons` and `labels` may be NULL, and then the rows are the search
   menu's rows. A row is a button with an optional icon, the title and an optional dimmed shortcut label. */
static int menu_show(const char *const *titles, const char *const *icons, const char *const *labels, int count,
                     gesto_int_cb choose, gesto_cb closed, void *ctx, gesto_release release) {
    gesto_search_menu_close();
    int x = 0, y = 0;
    if (anchor_window == NULL || titles == NULL || count <= 0 || !search_pointer(&x, &y)) {
        if (release != NULL) {
            release(ctx);
        }
        return 0;
    }
    /* The popover is placed in logical pixels, the pointer is in device pixels of the monitor it is on. */
    int work_x, work_y, work_width, work_height, scale = 1;
    gesto_overlay_workarea(x, y, &work_x, &work_y, &work_width, &work_height, &scale);
    if (scale < 1) {
        scale = 1;
    }
    menu_state *state = g_new0(menu_state, 1);
    state->choose = choose;
    state->closed = closed;
    state->release = release;
    state->ctx = ctx;
    state->chosen = -1;

    GtkWidget *content = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
    GdkDisplay *display = gdk_display_get_default();
    for (int index = 0; index < count; index++) {
        GtkWidget *row = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 8);
        /* Only an icon the theme has is shown; an unknown name leaves the row without one. */
        if (icons != NULL && icons[index] != NULL && icons[index][0] != '\0' &&
            gtk_icon_theme_has_icon(gtk_icon_theme_get_for_display(display), icons[index])) {
            gtk_box_append(GTK_BOX(row), gtk_image_new_from_icon_name(icons[index]));
        }
        GtkWidget *label = gtk_label_new(titles[index]);
        gtk_label_set_xalign(GTK_LABEL(label), 0.0f);
        gtk_widget_set_halign(label, GTK_ALIGN_START);
        gtk_widget_set_hexpand(label, TRUE);
        gtk_box_append(GTK_BOX(row), label);
        if (labels != NULL && labels[index] != NULL && labels[index][0] != '\0') {
            GtkWidget *accel = gtk_label_new(labels[index]);
            gtk_label_set_xalign(GTK_LABEL(accel), 1.0f);
            gtk_widget_add_css_class(accel, "gesto-menu-accel");
            gtk_box_append(GTK_BOX(row), accel);
        }
        GtkWidget *button = gtk_button_new();
        gtk_button_set_child(GTK_BUTTON(button), row);
        gtk_button_set_has_frame(GTK_BUTTON(button), FALSE);
        /* No keyboard navigation (as on macOS): a row never takes focus, so Enter or Space cannot choose it. */
        gtk_widget_set_focusable(button, FALSE);
        g_object_set_data(G_OBJECT(button), "gesto-row", GINT_TO_POINTER(index));
        g_signal_connect(button, "clicked", G_CALLBACK(menu_row_clicked), state);
        gtk_box_append(GTK_BOX(content), button);
    }
    /* Capture phase: sees the press before the row's own click gesture does. */
    GtkGesture *press = gtk_gesture_click_new();
    gtk_event_controller_set_propagation_phase(GTK_EVENT_CONTROLLER(press), GTK_PHASE_CAPTURE);
    g_signal_connect(press, "pressed", G_CALLBACK(menu_pressed), state);
    gtk_widget_add_controller(content, GTK_EVENT_CONTROLLER(press));
    GtkWidget *popover = gtk_popover_new();
    gtk_widget_add_css_class(popover, "gesto-search-menu");
    gtk_popover_set_autohide(GTK_POPOVER(popover), TRUE);
    gtk_popover_set_has_arrow(GTK_POPOVER(popover), FALSE);
    gtk_popover_set_child(GTK_POPOVER(popover), content);
    GtkGesture *outside = gtk_gesture_click_new();
    /* Button 0 listens to every button, so a right or middle click outside closes the menu too. */
    gtk_gesture_single_set_button(GTK_GESTURE_SINGLE(outside), 0);
    gtk_event_controller_set_propagation_phase(GTK_EVENT_CONTROLLER(outside), GTK_PHASE_CAPTURE);
    g_signal_connect(outside, "pressed", G_CALLBACK(menu_outside_pressed), state);
    gtk_widget_add_controller(popover, GTK_EVENT_CONTROLLER(outside));
    GdkRectangle target = { x / scale, y / scale, 1, 1 };
    gtk_popover_set_pointing_to(GTK_POPOVER(popover), &target);
    g_signal_connect(popover, "closed", G_CALLBACK(menu_closed), state);
    gtk_widget_set_parent(popover, anchor_box);
    state->popover = popover;
    active_menu = state;

    /* Mapped, but never presented: no focus request. */
    gtk_widget_set_visible(anchor_window, TRUE);
    gtk_popover_popup(GTK_POPOVER(popover));
    return 1;
}

int gesto_search_menu_show(const char *const *titles, int count, gesto_int_cb choose, gesto_cb closed, void *ctx, gesto_release release) {
    return menu_show(titles, NULL, NULL, count, choose, closed, ctx, release);
}

int gesto_function_menu_show(const char *const *titles, const char *const *icons, const char *const *labels, int count,
                             gesto_int_cb choose, gesto_cb closed, void *ctx, gesto_release release) {
    return menu_show(titles, icons, labels, count, choose, closed, ctx, release);
}

/* ---- Opening things ---- */

/* A launch context that carries the X server time, so the started program may take the focus. */
static GdkAppLaunchContext *launch_context_new(void) {
    GdkDisplay *display = gdk_display_get_default();
    if (display == NULL) {
        return NULL;
    }
    GdkAppLaunchContext *context = gdk_display_get_app_launch_context(display);
    if (anchor_window != NULL && GDK_IS_X11_DISPLAY(display)) {
        GdkSurface *surface = gtk_native_get_surface(GTK_NATIVE(anchor_window));
        if (surface != NULL) {
            gdk_app_launch_context_set_timestamp(context, gdk_x11_get_server_time(surface));
        }
    }
    return context;
}

typedef struct {
    GdkAppLaunchContext *context;
    gesto_cb failed;
    gesto_release release;
    void *ctx;
} web_launch;

static void web_uri_launched(GObject *source, GAsyncResult *result, gpointer data) {
    (void)source;
    web_launch *launch = data;
    GError *error = NULL;
    gboolean ok = g_app_info_launch_default_for_uri_finish(result, &error);
    g_clear_error(&error);
    if (!ok && launch->failed != NULL) {
        launch->failed(launch->ctx);
    }
    if (launch->release != NULL) {
        launch->release(launch->ctx);
    }
    /* The launch context stays alive until here. */
    g_object_unref(launch->context);
    g_free(launch);
}

int gesto_open_web_uri(const char *uri, gesto_cb failed, void *ctx, gesto_release release) {
    GdkAppLaunchContext *context = NULL;
    if (uri != NULL && (g_ascii_strncasecmp(uri, "https://", 8) == 0 || g_ascii_strncasecmp(uri, "http://", 7) == 0)) {
        context = launch_context_new();
    }
    if (context == NULL) {
        if (release != NULL) {
            release(ctx);
        }
        return 0;
    }
    web_launch *launch = g_new0(web_launch, 1);
    launch->context = context;
    launch->failed = failed;
    launch->release = release;
    launch->ctx = ctx;
    g_app_info_launch_default_for_uri_async(uri, G_APP_LAUNCH_CONTEXT(context), NULL, web_uri_launched, launch);
    return 1;
}

/* display_name is the application name of the startup notification ("Files" or "Dateien"); it is not shown. */
int gesto_open_files_window(const char *display_name) {
    GdkAppLaunchContext *context = launch_context_new();
    if (context == NULL) {
        return 0;
    }
    GError *error = NULL;
    GAppInfo *info = g_app_info_create_from_commandline("nautilus --new-window", display_name != NULL ? display_name : "Files",
                                                        G_APP_INFO_CREATE_SUPPORTS_STARTUP_NOTIFICATION, &error);
    gboolean started = FALSE;
    if (info != NULL) {
        started = g_app_info_launch(info, NULL, G_APP_LAUNCH_CONTEXT(context), &error);
        g_object_unref(info);
    }
    g_clear_error(&error);
    g_object_unref(context);
    return started ? 1 : 0;
}

#endif
