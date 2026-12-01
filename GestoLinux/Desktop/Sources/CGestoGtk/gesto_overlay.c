#include "CGestoGtk.h"

#if defined(__linux__)

#include <gtk/gtk.h>
#include <gdk/x11/gdkx.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>

/*
 * HUD and help bar for X11 (issue #172).
 *
 * GTK 4 cannot position toplevels or keep them from taking focus, so both windows are realized first and
 * then turned into override-redirect windows with Xlib: the window manager never manages them, they get
 * no focus (input hint false), and an empty input region lets clicks pass through. They are shown with
 * gtk_widget_set_visible, never gtk_window_present (which asks for focus). GTK may move a toplevel back
 * when its size changes, so every show and update moves the window again and re-applies the empty input
 * region. No animations, no transitions.
 *
 * Where the windows go is decided in Swift (OverlayPlacement, issue #177). This file only measures a window's
 * natural size, shows it at a given place and hides it.
 */

#define HELP_BAR_ROW_LIMIT 8

static const char *overlay_css =
    ".gesto-overlay { background-color: rgba(30, 30, 30, 0.88); color: #ffffff; border-radius: 12px; padding: 10px 14px; }"
    ".gesto-hud-arrows { font-size: 22pt; font-weight: bold; }"
    ".gesto-hud-label { font-size: 11pt; }"
    ".gesto-help-title { font-weight: bold; margin-bottom: 6px; }"
    ".gesto-help-arrows { font-weight: bold; margin-right: 12px; }"
    "window.gesto-overlay-window { background: transparent; }";

static gboolean overlay_ready = FALSE;

static GtkWidget *hud_window = NULL;
static GtkWidget *hud_arrows = NULL;
static GtkWidget *hud_label = NULL;
static guint hud_text_timer = 0;

static GtkWidget *help_window = NULL;
static GtkWidget *help_title = NULL;
static GtkWidget *help_grid = NULL;
static guint help_timer = 0;

static Display *x_display(void) {
    return gdk_x11_display_get_xdisplay(gdk_display_get_default());
}

static Window x_window(GtkWidget *window) {
    return gdk_x11_surface_get_xid(gtk_native_get_surface(GTK_NATIVE(window)));
}

static void make_unmanaged(GtkWidget *window) {
    gtk_widget_realize(window);
    Display *display = x_display();
    Window xid = x_window(window);
    XSetWindowAttributes attributes;
    attributes.override_redirect = True;
    XChangeWindowAttributes(display, xid, CWOverrideRedirect, &attributes);
    XWMHints *hints = XAllocWMHints();
    if (hints != NULL) {
        hints->flags = InputHint;
        hints->input = False;
        XSetWMHints(display, xid, hints);
        XFree(hints);
    }
}

static void clear_input_region(GtkWidget *window) {
    cairo_region_t *empty = cairo_region_create();
    gdk_surface_set_input_region(gtk_native_get_surface(GTK_NATIVE(window)), empty);
    cairo_region_destroy(empty);
}

static GtkWidget *overlay_window_new(GtkWidget *content) {
    GtkWidget *window = gtk_window_new();
    gtk_window_set_decorated(GTK_WINDOW(window), FALSE);
    gtk_window_set_resizable(GTK_WINDOW(window), FALSE);
    gtk_widget_add_css_class(window, "gesto-overlay-window");
    gtk_widget_add_css_class(content, "gesto-overlay");
    gtk_window_set_child(GTK_WINDOW(window), content);
    make_unmanaged(window);
    return window;
}

/* Pointer position in X11 device pixels; FALSE if the pointer is on another screen. */
static gboolean pointer_position(int *x, int *y) {
    Display *display = x_display();
    Window root = DefaultRootWindow(display);
    Window root_return, child_return;
    int win_x, win_y;
    unsigned int mask;
    return XQueryPointer(display, root, &root_return, &child_return, x, y, &win_x, &win_y, &mask);
}

/* The monitor that contains (x, y): its work area (panels excluded) and its scale factor, in device pixels.
   The monitor is chosen by its whole geometry, not by its work area, so a pointer above a panel still finds
   its monitor. The first monitor is the fallback. */
typedef struct {
    GdkRectangle workarea;
    int scale;
} monitor_info;

static monitor_info monitor_at(int x, int y) {
    monitor_info result = { { 0, 0, 1920, 1080 }, 1 };
    GListModel *monitors = gdk_display_get_monitors(gdk_display_get_default());
    guint count = g_list_model_get_n_items(monitors);
    for (guint index = 0; index < count; index++) {
        GdkMonitor *monitor = g_list_model_get_item(monitors, index);
        GdkRectangle geometry;
        gdk_monitor_get_geometry(monitor, &geometry);
        int scale = gdk_monitor_get_scale_factor(monitor);
        GdkRectangle workarea = geometry;
        if (GDK_IS_X11_MONITOR(monitor)) {
            gdk_x11_monitor_get_workarea(monitor, &workarea);
        }
        g_object_unref(monitor);
        geometry.x *= scale;
        geometry.y *= scale;
        geometry.width *= scale;
        geometry.height *= scale;
        workarea.x *= scale;
        workarea.y *= scale;
        workarea.width *= scale;
        workarea.height *= scale;
        gboolean contains = x >= geometry.x && x < geometry.x + geometry.width &&
                            y >= geometry.y && y < geometry.y + geometry.height;
        if (index == 0 || contains) {
            result.workarea = workarea;
            result.scale = scale;
        }
        if (contains) {
            break;
        }
    }
    return result;
}

/* Natural size of `window` in device pixels. */
static void natural_size(GtkWidget *window, int *width, int *height) {
    int scale = gtk_widget_get_scale_factor(window);
    int natural = 0;
    gtk_widget_measure(window, GTK_ORIENTATION_HORIZONTAL, -1, NULL, &natural, NULL, NULL);
    *width = natural * scale;
    gtk_widget_measure(window, GTK_ORIENTATION_VERTICAL, natural, NULL, &natural, NULL, NULL);
    *height = natural * scale;
}

/* Gives a hidden window the size of its current content before it is shown. GTK keeps the size from the
   last layout of a realized toplevel, so content set while hidden would otherwise be clipped. Returns the
   size in device pixels. */
static void fit_hidden_window(GtkWidget *window, int *width, int *height) {
    int scale = gtk_widget_get_scale_factor(window);
    natural_size(window, width, height);
    gtk_window_set_default_size(GTK_WINDOW(window), *width / scale, *height / scale);
}

/* Moves and resizes in one request, so the first visible frame already has the final geometry. */
static void place_and_size_window(GtkWidget *window, int x, int y, int width, int height) {
    Display *display = x_display();
    XMoveResizeWindow(display, x_window(window), x, y, (unsigned int)width, (unsigned int)height);
    XFlush(display);
}

int gesto_overlay_init(void) {
    if (overlay_ready) {
        return 1;
    }
    GdkDisplay *display = gdk_display_get_default();
    if (display == NULL || !GDK_IS_X11_DISPLAY(display)) {
        return 0;
    }
    gesto_load_css(overlay_css);

    GtkWidget *hud_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    hud_arrows = gtk_label_new("");
    hud_label = gtk_label_new("");
    gtk_widget_add_css_class(hud_arrows, "gesto-hud-arrows");
    gtk_widget_add_css_class(hud_label, "gesto-hud-label");
    gtk_box_append(GTK_BOX(hud_box), hud_arrows);
    gtk_box_append(GTK_BOX(hud_box), hud_label);
    hud_window = overlay_window_new(hud_box);

    GtkWidget *help_box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 2);
    help_title = gtk_label_new("");
    gtk_widget_add_css_class(help_title, "gesto-help-title");
    gtk_label_set_xalign(GTK_LABEL(help_title), 0);
    help_grid = gtk_grid_new();
    gtk_grid_set_row_spacing(GTK_GRID(help_grid), 2);
    gtk_box_append(GTK_BOX(help_box), help_title);
    gtk_box_append(GTK_BOX(help_box), help_grid);
    help_window = overlay_window_new(help_box);

    overlay_ready = TRUE;
    return 1;
}

static void cancel_hud_text_timer(void) {
    if (hud_text_timer != 0) {
        g_source_remove(hud_text_timer);
        hud_text_timer = 0;
    }
}

int gesto_overlay_pointer(int *x, int *y) {
    if (!overlay_ready) {
        return 0;
    }
    return pointer_position(x, y) ? 1 : 0;
}

void gesto_overlay_workarea(int x, int y, int *out_x, int *out_y, int *out_width, int *out_height, int *out_scale) {
    monitor_info info = monitor_at(x, y);
    *out_x = info.workarea.x;
    *out_y = info.workarea.y;
    *out_width = info.workarea.width;
    *out_height = info.workarea.height;
    *out_scale = info.scale;
}

void gesto_hud_set_content(const char *arrows, const char *label, int *width, int *height) {
    *width = 0;
    *height = 0;
    if (!overlay_ready) {
        return;
    }
    gtk_label_set_text(GTK_LABEL(hud_arrows), arrows != NULL ? arrows : "");
    gboolean has_label = label != NULL && label[0] != '\0';
    gtk_label_set_text(GTK_LABEL(hud_label), has_label ? label : "");
    gtk_widget_set_visible(hud_label, has_label);
    natural_size(hud_window, width, height);
}

void gesto_hud_show_at(int x, int y, int width, int height) {
    if (!overlay_ready) {
        return;
    }
    cancel_hud_text_timer();
    /* The size is set explicitly every time: the first show kept the size of the empty window (the text
       arrives after it), clipping the label. GTK is told as well, so its surface follows. */
    int scale = gtk_widget_get_scale_factor(hud_window);
    gtk_window_set_default_size(GTK_WINDOW(hud_window), width / scale, height / scale);
    gtk_widget_set_visible(hud_window, TRUE);
    place_and_size_window(hud_window, x, y, width, height);
    clear_input_region(hud_window);
}

void gesto_hud_hide(void) {
    if (!overlay_ready) {
        return;
    }
    cancel_hud_text_timer();
    gtk_widget_set_visible(hud_window, FALSE);
}

static gboolean hud_text_expired(gpointer unused) {
    (void)unused;
    hud_text_timer = 0;
    gtk_widget_set_visible(hud_window, FALSE);
    return G_SOURCE_REMOVE;
}

void gesto_hud_hide_after(unsigned milliseconds) {
    if (!overlay_ready) {
        return;
    }
    cancel_hud_text_timer();
    hud_text_timer = g_timeout_add(milliseconds, hud_text_expired, NULL);
}

static void cancel_help_timer(void) {
    if (help_timer != 0) {
        g_source_remove(help_timer);
        help_timer = 0;
    }
}

static gboolean help_bar_expired(gpointer unused) {
    (void)unused;
    help_timer = 0;
    gtk_widget_set_visible(help_window, FALSE);
    return G_SOURCE_REMOVE;
}

void gesto_help_bar_set_content(const char *title, const char *const *arrows, const char *const *labels, int count, int *width, int *height) {
    *width = 0;
    *height = 0;
    if (!overlay_ready) {
        return;
    }
    gtk_label_set_text(GTK_LABEL(help_title), title != NULL ? title : "");
    GtkWidget *child;
    while ((child = gtk_widget_get_first_child(help_grid)) != NULL) {
        gtk_grid_remove(GTK_GRID(help_grid), child);
    }
    int rows = count < HELP_BAR_ROW_LIMIT ? count : HELP_BAR_ROW_LIMIT;
    for (int row = 0; row < rows; row++) {
        GtkWidget *arrow_label = gtk_label_new(arrows[row] != NULL ? arrows[row] : "");
        GtkWidget *action_label = gtk_label_new(labels[row] != NULL ? labels[row] : "");
        gtk_widget_add_css_class(arrow_label, "gesto-help-arrows");
        gtk_label_set_xalign(GTK_LABEL(arrow_label), 0);
        gtk_label_set_xalign(GTK_LABEL(action_label), 0);
        gtk_grid_attach(GTK_GRID(help_grid), arrow_label, 0, row, 1, 1);
        gtk_grid_attach(GTK_GRID(help_grid), action_label, 1, row, 1, 1);
    }
    cancel_help_timer();
    gtk_widget_set_visible(help_window, FALSE);
    fit_hidden_window(help_window, width, height);
}

void gesto_help_bar_show_at(int x, int y, int width, int height, unsigned seconds) {
    if (!overlay_ready) {
        return;
    }
    cancel_help_timer();
    gtk_widget_set_visible(help_window, TRUE);
    place_and_size_window(help_window, x, y, width, height);
    clear_input_region(help_window);
    help_timer = g_timeout_add_seconds(seconds, help_bar_expired, NULL);
}

void gesto_help_bar_hide(void) {
    if (!overlay_ready) {
        return;
    }
    cancel_help_timer();
    gtk_widget_set_visible(help_window, FALSE);
}

#endif
