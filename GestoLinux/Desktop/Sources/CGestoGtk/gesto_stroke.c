#include "CGestoGtk.h"

#if defined(__linux__)

#include <gtk/gtk.h>

/*
 * Drawing area of the gesture dialog (issue #343): the user draws a stroke with any mouse button, the area shows
 * it and reports it to Swift, which recognizes it. Nothing leaves the dialog. GTK 4.6 is the baseline.
 */

typedef struct {
    double x;
    double y;
} stroke_point;

typedef struct {
    GtkWidget *area;
    GArray *points;
    double line_width;
    unsigned rgb;
    double start_x;
    double start_y;
    gboolean active;
    gesto_stroke_cb cb;
    void *context;
    gesto_release release;
} stroke_state;

static void stroke_state_free(gpointer data) {
    stroke_state *state = data;
    if (state->release != NULL) {
        state->release(state->context);
    }
    g_array_unref(state->points);
    g_free(state);
}

static stroke_state *stroke_state_of(GtkWidget *area) {
    return g_object_get_data(G_OBJECT(area), "gesto-stroke");
}

static void stroke_report(stroke_state *state, int phase, double x, double y) {
    if (state->cb != NULL) {
        state->cb(state->context, phase, x, y);
    }
}

static void stroke_add(stroke_state *state, double x, double y) {
    stroke_point point = { x, y };
    g_array_append_val(state->points, point);
}

static void stroke_draw(GtkDrawingArea *area, cairo_t *cr, int width, int height, gpointer data) {
    (void)area;
    stroke_state *state = data;
    cairo_rectangle(cr, 0.5, 0.5, width - 1, height - 1);
    cairo_set_source_rgba(cr, 0.5, 0.5, 0.5, 0.08);
    cairo_fill_preserve(cr);
    cairo_set_source_rgba(cr, 0.5, 0.5, 0.5, 0.5);
    cairo_set_line_width(cr, 1);
    cairo_stroke(cr);
    if (state->points->len == 0) {
        return;
    }
    cairo_set_source_rgb(cr, ((state->rgb >> 16) & 0xFF) / 255.0, ((state->rgb >> 8) & 0xFF) / 255.0,
                         (state->rgb & 0xFF) / 255.0);
    cairo_set_line_width(cr, state->line_width);
    cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND);
    cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND);
    stroke_point first = g_array_index(state->points, stroke_point, 0);
    cairo_move_to(cr, first.x, first.y);
    /* From the first point again, so a stroke of one point already shows its round cap. */
    for (guint index = 0; index < state->points->len; index++) {
        stroke_point point = g_array_index(state->points, stroke_point, index);
        cairo_line_to(cr, point.x, point.y);
    }
    cairo_stroke(cr);
}

static void stroke_begin(GtkGestureDrag *gesture, double x, double y, gpointer data) {
    (void)gesture;
    stroke_state *state = stroke_state_of(data);
    state->active = TRUE;
    state->start_x = x;
    state->start_y = y;
    g_array_set_size(state->points, 0);
    stroke_add(state, x, y);
    gtk_widget_queue_draw(state->area);
    stroke_report(state, 0, x, y);
}

/* GTK combines the motion events of one frame; the positions in between are still in the event's history. */
static void stroke_history(stroke_state *state, GtkGesture *gesture, double x, double y) {
    GdkEvent *event = gtk_event_controller_get_current_event(GTK_EVENT_CONTROLLER(gesture));
    if (event == NULL || gdk_event_get_event_type(event) != GDK_MOTION_NOTIFY) {
        return;
    }
    double surface_x = 0;
    double surface_y = 0;
    if (!gdk_event_get_position(event, &surface_x, &surface_y)) {
        return;
    }
    guint count = 0;
    GdkTimeCoord *history = gdk_event_get_history(event, &count);
    for (guint index = 0; index < count; index++) {
        double history_x = history[index].axes[GDK_AXIS_X] + x - surface_x;
        double history_y = history[index].axes[GDK_AXIS_Y] + y - surface_y;
        stroke_add(state, history_x, history_y);
        stroke_report(state, 1, history_x, history_y);
    }
    g_free(history);
}

static void stroke_update(GtkGestureDrag *gesture, double offset_x, double offset_y, gpointer data) {
    stroke_state *state = stroke_state_of(data);
    if (!state->active) {
        return;
    }
    double x = state->start_x + offset_x;
    double y = state->start_y + offset_y;
    stroke_history(state, GTK_GESTURE(gesture), x, y);
    stroke_add(state, x, y);
    gtk_widget_queue_draw(state->area);
    stroke_report(state, 1, x, y);
}

static void stroke_end(GtkGestureDrag *gesture, double offset_x, double offset_y, gpointer data) {
    (void)gesture;
    stroke_state *state = stroke_state_of(data);
    if (!state->active) {
        return;
    }
    state->active = FALSE;
    stroke_report(state, 2, state->start_x + offset_x, state->start_y + offset_y);
}

static void stroke_cancel(GtkGesture *gesture, GdkEventSequence *sequence, gpointer data) {
    (void)gesture;
    (void)sequence;
    stroke_state *state = stroke_state_of(data);
    if (!state->active) {
        return;
    }
    state->active = FALSE;
    g_array_set_size(state->points, 0);
    gtk_widget_queue_draw(state->area);
    stroke_report(state, 3, 0, 0);
}

void *gesto_stroke_area_new(int width, int height, int line_width, unsigned rgb) {
    GtkWidget *area = gtk_drawing_area_new();
    gtk_drawing_area_set_content_width(GTK_DRAWING_AREA(area), width);
    gtk_drawing_area_set_content_height(GTK_DRAWING_AREA(area), height);
    gtk_widget_set_halign(area, GTK_ALIGN_CENTER);
    stroke_state *state = g_new0(stroke_state, 1);
    state->area = area;
    state->points = g_array_new(FALSE, FALSE, sizeof(stroke_point));
    state->line_width = line_width;
    state->rgb = rgb;
    g_object_set_data_full(G_OBJECT(area), "gesto-stroke", state, stroke_state_free);
    gtk_drawing_area_set_draw_func(GTK_DRAWING_AREA(area), stroke_draw, state, NULL);
    GtkGesture *drag = gtk_gesture_drag_new();
    /* Any mouse button draws, also the one of the trigger (the daemon leaves it to the dialog). */
    gtk_gesture_single_set_button(GTK_GESTURE_SINGLE(drag), 0);
    g_signal_connect(drag, "drag-begin", G_CALLBACK(stroke_begin), area);
    g_signal_connect(drag, "drag-update", G_CALLBACK(stroke_update), area);
    g_signal_connect(drag, "drag-end", G_CALLBACK(stroke_end), area);
    g_signal_connect(drag, "cancel", G_CALLBACK(stroke_cancel), area);
    gtk_widget_add_controller(area, GTK_EVENT_CONTROLLER(drag));
    return area;
}

void gesto_stroke_area_connect(void *area, gesto_stroke_cb cb, void *ctx, gesto_release release) {
    stroke_state *state = stroke_state_of(GTK_WIDGET(area));
    state->cb = cb;
    state->context = ctx;
    state->release = release;
}

#endif
