#include "CGestoGtk.h"

#if defined(__linux__)

#include <gtk/gtk.h>
#include <gdk/x11/gdkx.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/extensions/shape.h>
#include <cairo-xlib.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

/*
 * Trail line for X11 (issue #177).
 *
 * One override-redirect window with a 32-bit ARGB visual covers the monitor on which the stroke started.
 * An empty ShapeInput region lets every click pass through, and the window manager never manages it.
 * Segments are drawn incrementally with cairo-xlib: one line from the last point to the current pointer per
 * call. CAIRO_OPERATOR_SOURCE replaces pixels instead of blending, so overlapping segments of one stroke do
 * not add up their transparency. There is no GTK frame clock, no redraw of the whole monitor, no animation
 * and no timer: drawing happens only when the daemon sends a coalesced point.
 *
 * Without a compositing manager an ARGB window would show as an opaque black rectangle, so the trail is
 * only mapped when _NET_WM_CM_S<n> has an owner.
 */

#define TRAIL_MAX_WIDTH 32

static Display *trail_display = NULL;
static Window trail_window = None;
static cairo_surface_t *trail_surface = NULL;
static cairo_t *trail_cr = NULL;
static gboolean trail_ready = FALSE;

static int monitor_x = 0;
static int monitor_y = 0;
static int monitor_width = 1;
static int monitor_height = 1;
static int monitor_scale = 1;

static gboolean trail_shown = FALSE;
static gboolean trail_compositor = FALSE;
/* Last drawn point, relative to the window. */
static int last_x = 0;
static int last_y = 0;
/* Bounding box of everything drawn since the stroke began, relative to the window. */
static gboolean box_valid = FALSE;
static double box_x0 = 0;
static double box_y0 = 0;
static double box_x1 = 0;
static double box_y1 = 0;

static double style_width = 4.0;
static double style_red = 0.2078;
static double style_green = 0.5176;
static double style_blue = 0.8941;
static double style_alpha = 0.85;

/* Geometry of the monitor that contains (x, y) in device pixels; the first monitor as fallback. */
static GdkRectangle trail_monitor_at(int x, int y, int *scale_out) {
    GdkRectangle result = { 0, 0, 1920, 1080 };
    int result_scale = 1;
    GListModel *monitors = gdk_display_get_monitors(gdk_display_get_default());
    guint count = g_list_model_get_n_items(monitors);
    for (guint index = 0; index < count; index++) {
        GdkMonitor *monitor = g_list_model_get_item(monitors, index);
        GdkRectangle geometry;
        gdk_monitor_get_geometry(monitor, &geometry);
        int scale = gdk_monitor_get_scale_factor(monitor);
        g_object_unref(monitor);
        geometry.x *= scale;
        geometry.y *= scale;
        geometry.width *= scale;
        geometry.height *= scale;
        gboolean contains = x >= geometry.x && x < geometry.x + geometry.width &&
                            y >= geometry.y && y < geometry.y + geometry.height;
        if (index == 0 || contains) {
            result = geometry;
            result_scale = scale;
        }
        if (contains) {
            break;
        }
    }
    *scale_out = result_scale;
    return result;
}

static gboolean has_compositor(void) {
    char name[32];
    snprintf(name, sizeof(name), "_NET_WM_CM_S%d", DefaultScreen(trail_display));
    Atom selection = XInternAtom(trail_display, name, False);
    return XGetSelectionOwner(trail_display, selection) != None;
}

static void extend_box(double x, double y, double radius) {
    if (!box_valid) {
        box_x0 = x - radius;
        box_y0 = y - radius;
        box_x1 = x + radius;
        box_y1 = y + radius;
        box_valid = TRUE;
        return;
    }
    box_x0 = fmin(box_x0, x - radius);
    box_y0 = fmin(box_y0, y - radius);
    box_x1 = fmax(box_x1, x + radius);
    box_y1 = fmax(box_y1, y + radius);
}

int gesto_trail_init(void) {
    if (trail_ready) {
        return 1;
    }
    GdkDisplay *display = gdk_display_get_default();
    if (display == NULL || !GDK_IS_X11_DISPLAY(display)) {
        return 0;
    }
    trail_display = gdk_x11_display_get_xdisplay(display);
    int event_base;
    int error_base;
    if (!XShapeQueryExtension(trail_display, &event_base, &error_base)) {
        return 0;
    }
    int screen = DefaultScreen(trail_display);
    XVisualInfo info;
    if (!XMatchVisualInfo(trail_display, screen, 32, TrueColor, &info)) {
        return 0;
    }
    Window root = RootWindow(trail_display, screen);
    Colormap colormap = XCreateColormap(trail_display, root, info.visual, AllocNone);
    XSetWindowAttributes attributes;
    memset(&attributes, 0, sizeof(attributes));
    attributes.override_redirect = True;
    attributes.background_pixel = 0;
    attributes.border_pixel = 0;
    attributes.colormap = colormap;
    trail_window = XCreateWindow(
        trail_display, root, 0, 0, 1, 1, 0, 32, InputOutput, info.visual,
        CWOverrideRedirect | CWBackPixel | CWBorderPixel | CWColormap, &attributes);
    /* An empty input shape: no pointer event ever reaches this window. */
    XShapeCombineRectangles(trail_display, trail_window, ShapeInput, 0, 0, NULL, 0, ShapeSet, Unsorted);
    trail_surface = cairo_xlib_surface_create(trail_display, trail_window, info.visual, 1, 1);
    trail_cr = cairo_create(trail_surface);
    cairo_set_line_cap(trail_cr, CAIRO_LINE_CAP_ROUND);
    cairo_set_line_join(trail_cr, CAIRO_LINE_JOIN_ROUND);
    cairo_set_operator(trail_cr, CAIRO_OPERATOR_SOURCE);
    trail_ready = TRUE;
    return 1;
}

void gesto_trail_set_style(int width, unsigned rgb, int alpha_permille) {
    if (width < 1) {
        width = 1;
    }
    if (width > TRAIL_MAX_WIDTH) {
        width = TRAIL_MAX_WIDTH;
    }
    if (alpha_permille < 0) {
        alpha_permille = 0;
    }
    if (alpha_permille > 1000) {
        alpha_permille = 1000;
    }
    style_width = width;
    style_red = ((rgb >> 16) & 0xFF) / 255.0;
    style_green = ((rgb >> 8) & 0xFF) / 255.0;
    style_blue = (rgb & 0xFF) / 255.0;
    style_alpha = alpha_permille / 1000.0;
}

void gesto_trail_begin(int x, int y) {
    if (!trail_ready) {
        return;
    }
    gesto_trail_hide();
    int scale = 1;
    GdkRectangle monitor = trail_monitor_at(x, y, &scale);
    if (monitor.width != monitor_width || monitor.height != monitor_height ||
        monitor.x != monitor_x || monitor.y != monitor_y) {
        XMoveResizeWindow(trail_display, trail_window, monitor.x, monitor.y,
                          (unsigned int)monitor.width, (unsigned int)monitor.height);
        /* The window must have its new size before cairo is told about it, or cairo clips at the old one. */
        XSync(trail_display, False);
        cairo_xlib_surface_set_size(trail_surface, monitor.width, monitor.height);
    }
    monitor_x = monitor.x;
    monitor_y = monitor.y;
    monitor_width = monitor.width;
    monitor_height = monitor.height;
    monitor_scale = scale;
    trail_compositor = has_compositor();
    last_x = x - monitor_x;
    last_y = y - monitor_y;
    box_valid = FALSE;
}

static void draw_segment(int from_x, int from_y, int to_x, int to_y) {
    double width = style_width * monitor_scale;
    cairo_set_operator(trail_cr, CAIRO_OPERATOR_SOURCE);
    cairo_set_line_width(trail_cr, width);
    cairo_set_source_rgba(trail_cr, style_red, style_green, style_blue, style_alpha);
    cairo_move_to(trail_cr, from_x, from_y);
    cairo_line_to(trail_cr, to_x, to_y);
    cairo_stroke(trail_cr);
    extend_box(from_x, from_y, width / 2 + 2);
    extend_box(to_x, to_y, width / 2 + 2);
    cairo_surface_flush(trail_surface);
    XFlush(trail_display);
}

void gesto_trail_point(void) {
    if (!trail_shown) {
        return;
    }
    Window root_return;
    Window child_return;
    int root_x;
    int root_y;
    int window_x;
    int window_y;
    unsigned int mask;
    if (!XQueryPointer(trail_display, DefaultRootWindow(trail_display), &root_return, &child_return,
                       &root_x, &root_y, &window_x, &window_y, &mask)) {
        return;
    }
    int x = root_x - monitor_x;
    int y = root_y - monitor_y;
    if (x == last_x && y == last_y) {
        return;
    }
    draw_segment(last_x, last_y, x, y);
    last_x = x;
    last_y = y;
}

void gesto_trail_show(void) {
    if (!trail_ready || !trail_compositor || trail_shown) {
        return;
    }
    XMapRaised(trail_display, trail_window);
    trail_shown = TRUE;
    gesto_trail_point();
}

void gesto_trail_hide(void) {
    if (!trail_ready || !trail_shown) {
        box_valid = FALSE;
        return;
    }
    if (box_valid) {
        cairo_set_operator(trail_cr, CAIRO_OPERATOR_CLEAR);
        cairo_rectangle(trail_cr, box_x0, box_y0, box_x1 - box_x0, box_y1 - box_y0);
        cairo_fill(trail_cr);
        cairo_set_operator(trail_cr, CAIRO_OPERATOR_SOURCE);
        cairo_surface_flush(trail_surface);
    }
    XUnmapWindow(trail_display, trail_window);
    XFlush(trail_display);
    trail_shown = FALSE;
    box_valid = FALSE;
}

int gesto_trail_has_compositor(void) {
    return trail_compositor ? 1 : 0;
}

#endif
