#include "CGestoGtk.h"

#if defined(__linux__)

#include <gtk/gtk.h>

/*
 * Thin widget wrappers for the settings window (issue #172): C types in, C types out, so Swift never
 * sees GTK headers, casts or deprecation warnings. GTK 4.6 is the baseline.
 */

typedef struct {
    gesto_cb cb;
    gesto_int_cb int_cb;
    gesto_text_cb text_cb;
    gesto_point_cb point_cb;
    void *ctx;
    gesto_release release;
} ui_closure;

static ui_closure *ui_closure_new(gesto_cb cb, gesto_int_cb int_cb, void *ctx, gesto_release release) {
    ui_closure *closure = g_new0(ui_closure, 1);
    closure->cb = cb;
    closure->int_cb = int_cb;
    closure->ctx = ctx;
    closure->release = release;
    return closure;
}

static void ui_closure_free(gpointer data, GClosure *unused) {
    (void)unused;
    ui_closure *closure = data;
    if (closure->release != NULL) {
        closure->release(closure->ctx);
    }
    g_free(closure);
}

void gesto_set_program_name(const char *name) {
    g_set_prgname(name);
}

int gesto_application_run(void *application) {
    return g_application_run(G_APPLICATION(application), 0, NULL);
}

void *gesto_window_new(void *application, const char *title, int width, int height) {
    GtkWidget *window = gtk_application_window_new(GTK_APPLICATION(application));
    gtk_window_set_title(GTK_WINDOW(window), title);
    gtk_window_set_default_size(GTK_WINDOW(window), width, height);
    return window;
}

void gesto_window_set_child(void *window, void *child) {
    gtk_window_set_child(GTK_WINDOW(window), GTK_WIDGET(child));
}

void gesto_window_present(void *window) {
    gtk_window_present(GTK_WINDOW(window));
}

void *gesto_dialog_window_new(void *parent, const char *title, int width, int height) {
    GtkWidget *window = gtk_window_new();
    gtk_window_set_title(GTK_WINDOW(window), title);
    gtk_window_set_default_size(GTK_WINDOW(window), width, height);
    gtk_window_set_transient_for(GTK_WINDOW(window), GTK_WINDOW(parent));
    gtk_window_set_modal(GTK_WINDOW(window), TRUE);
    return window;
}

void gesto_window_close(void *window) {
    gtk_window_close(GTK_WINDOW(window));
}

void *gesto_box_new(int vertical, int spacing) {
    return gtk_box_new(vertical ? GTK_ORIENTATION_VERTICAL : GTK_ORIENTATION_HORIZONTAL, spacing);
}

void gesto_box_append(void *box, void *child) {
    gtk_box_append(GTK_BOX(box), GTK_WIDGET(child));
}

void gesto_box_remove_all(void *box) {
    GtkWidget *child;
    while ((child = gtk_widget_get_first_child(GTK_WIDGET(box))) != NULL) {
        gtk_box_remove(GTK_BOX(box), child);
    }
}

void *gesto_label_new(const char *text) {
    GtkWidget *label = gtk_label_new(text);
    gtk_label_set_xalign(GTK_LABEL(label), 0);
    return label;
}

void gesto_label_set_text(void *label, const char *text) {
    gtk_label_set_text(GTK_LABEL(label), text);
}

void gesto_label_set_selectable(void *label, int selectable) {
    gtk_label_set_selectable(GTK_LABEL(label), selectable != 0);
}

void gesto_label_set_wrap(void *label, int wrap) {
    gtk_label_set_wrap(GTK_LABEL(label), wrap != 0);
    gtk_label_set_max_width_chars(GTK_LABEL(label), 60);
}

void gesto_label_set_width_chars(void *label, int characters) {
    gtk_label_set_width_chars(GTK_LABEL(label), characters);
}

void *gesto_separator_new(void) {
    return gtk_separator_new(GTK_ORIENTATION_HORIZONTAL);
}

void gesto_widget_add_class(void *widget, const char *name) {
    gtk_widget_add_css_class(GTK_WIDGET(widget), name);
}

void gesto_widget_set_margins(void *widget, int margin) {
    gtk_widget_set_margin_top(GTK_WIDGET(widget), margin);
    gtk_widget_set_margin_bottom(GTK_WIDGET(widget), margin);
    gtk_widget_set_margin_start(GTK_WIDGET(widget), margin);
    gtk_widget_set_margin_end(GTK_WIDGET(widget), margin);
}

void gesto_widget_set_hexpand(void *widget, int expand) {
    gtk_widget_set_hexpand(GTK_WIDGET(widget), expand != 0);
}

void gesto_widget_set_visible(void *widget, int visible) {
    gtk_widget_set_visible(GTK_WIDGET(widget), visible != 0);
}

void *gesto_expander_new(const char *title, void *child) {
    GtkWidget *expander = gtk_expander_new(title);
    gtk_expander_set_child(GTK_EXPANDER(expander), GTK_WIDGET(child));
    return expander;
}

void gesto_widget_set_sensitive(void *widget, int sensitive) {
    gtk_widget_set_sensitive(GTK_WIDGET(widget), sensitive != 0);
}

void gesto_widget_set_tooltip(void *widget, const char *text) {
    gtk_widget_set_tooltip_text(GTK_WIDGET(widget), text);
    gtk_accessible_update_property(GTK_ACCESSIBLE(widget), GTK_ACCESSIBLE_PROPERTY_LABEL, text, -1);
}

void *gesto_switch_new(void) {
    GtkWidget *toggle = gtk_switch_new();
    gtk_widget_set_valign(toggle, GTK_ALIGN_CENTER);
    return toggle;
}

void gesto_switch_set_active(void *gtk_switch, int active) {
    gtk_switch_set_active(GTK_SWITCH(gtk_switch), active != 0);
}

void *gesto_spin_new(int minimum, int maximum) {
    GtkWidget *spin = gtk_spin_button_new_with_range(minimum, maximum, 1);
    gtk_widget_set_valign(spin, GTK_ALIGN_CENTER);
    return spin;
}

void gesto_spin_set_value(void *spin, int value) {
    gtk_spin_button_set_value(GTK_SPIN_BUTTON(spin), value);
}

static void spin_trampoline(GtkSpinButton *spin, gpointer data) {
    ui_closure *closure = data;
    closure->int_cb(closure->ctx, gtk_spin_button_get_value_as_int(spin));
}

void gesto_spin_connect_changed(void *spin, gesto_int_cb cb, void *ctx, gesto_release release) {
    g_signal_connect_data(spin, "value-changed", G_CALLBACK(spin_trampoline),
                          ui_closure_new(NULL, cb, ctx, release), ui_closure_free, 0);
}

static void window_active_trampoline(GObject *object, GParamSpec *spec, gpointer data) {
    (void)spec;
    ui_closure *closure = data;
    closure->int_cb(closure->ctx, gtk_window_is_active(GTK_WINDOW(object)) ? 1 : 0);
}

void gesto_window_connect_active(void *window, gesto_int_cb cb, void *ctx, gesto_release release) {
    g_signal_connect_data(window, "notify::is-active", G_CALLBACK(window_active_trampoline),
                          ui_closure_new(NULL, cb, ctx, release), ui_closure_free, 0);
}

void *gesto_button_new(const char *label) {
    GtkWidget *button = gtk_button_new_with_label(label);
    gtk_widget_set_valign(button, GTK_ALIGN_CENTER);
    return button;
}

void gesto_button_set_label(void *button, const char *label) {
    gtk_button_set_label(GTK_BUTTON(button), label);
}

void *gesto_link_button_new(const char *uri, const char *label) {
    /* The user opens the page by clicking; GTK hands the address to the desktop's browser. The process itself
     * makes no network request. */
    GtkWidget *button = gtk_link_button_new_with_label(uri, label);
    gtk_widget_set_halign(button, GTK_ALIGN_START);
    gtk_widget_set_valign(button, GTK_ALIGN_CENTER);
    return button;
}

void gesto_link_button_set_uri(void *button, const char *uri) {
    gtk_link_button_set_uri(GTK_LINK_BUTTON(button), uri);
}

void *gesto_progress_new(void) {
    GtkWidget *bar = gtk_progress_bar_new();
    gtk_widget_set_hexpand(bar, TRUE);
    return bar;
}

void gesto_progress_set_fraction(void *bar, double fraction) {
    if (fraction < 0) {
        gtk_progress_bar_pulse(GTK_PROGRESS_BAR(bar));
    } else {
        gtk_progress_bar_set_fraction(GTK_PROGRESS_BAR(bar), fraction > 1 ? 1 : fraction);
    }
}

static void button_trampoline(GtkButton *button, gpointer data) {
    (void)button;
    ui_closure *closure = data;
    closure->cb(closure->ctx);
}

void gesto_button_connect_clicked(void *button, gesto_cb cb, void *ctx, gesto_release release) {
    g_signal_connect_data(button, "clicked", G_CALLBACK(button_trampoline),
                          ui_closure_new(cb, NULL, ctx, release), ui_closure_free, 0);
}

void *gesto_notebook_new(void) {
    return gtk_notebook_new();
}

void gesto_notebook_insert(void *notebook, void *page, const char *title, int position) {
    gtk_notebook_insert_page(GTK_NOTEBOOK(notebook), GTK_WIDGET(page), gtk_label_new(title), position);
}

void gesto_notebook_select(void *notebook, int position) {
    gtk_notebook_set_current_page(GTK_NOTEBOOK(notebook), position);
}

void *gesto_scrolled_new(void *child) {
    GtkWidget *scrolled = gtk_scrolled_window_new();
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(scrolled), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    gtk_scrolled_window_set_child(GTK_SCROLLED_WINDOW(scrolled), GTK_WIDGET(child));
    gtk_widget_set_vexpand(scrolled, TRUE);
    return scrolled;
}

/* ---- Scale, drop-down, colour button, search entry, position preview (issue #177) ---- */

void *gesto_scale_new(int minimum, int maximum) {
    GtkWidget *scale = gtk_scale_new_with_range(GTK_ORIENTATION_HORIZONTAL, minimum, maximum, 1);
    gtk_scale_set_draw_value(GTK_SCALE(scale), FALSE);
    gtk_widget_set_hexpand(scale, TRUE);
    gtk_widget_set_valign(scale, GTK_ALIGN_CENTER);
    return scale;
}

void gesto_scale_add_mark(void *scale, int value, const char *label) {
    gtk_scale_add_mark(GTK_SCALE(scale), value, GTK_POS_BOTTOM, label);
}

void gesto_scale_set_value(void *scale, int value) {
    gtk_range_set_value(GTK_RANGE(scale), value);
}

static void scale_trampoline(GtkRange *range, gpointer data) {
    ui_closure *closure = data;
    closure->int_cb(closure->ctx, (int)(gtk_range_get_value(range) + 0.5));
}

void gesto_scale_connect_changed(void *scale, gesto_int_cb cb, void *ctx, gesto_release release) {
    g_signal_connect_data(scale, "value-changed", G_CALLBACK(scale_trampoline),
                          ui_closure_new(NULL, cb, ctx, release), ui_closure_free, 0);
}

int gesto_scale_get_value(void *scale) {
    return (int)(gtk_range_get_value(GTK_RANGE(scale)) + 0.5);
}

typedef struct {
    ui_closure *closure;
    GtkRange *range;
    unsigned delay_ms;
    guint timer;
} settle_state;

static gboolean settle_fire(gpointer data) {
    settle_state *state = data;
    state->timer = 0;
    state->closure->int_cb(state->closure->ctx, (int)(gtk_range_get_value(state->range) + 0.5));
    return G_SOURCE_REMOVE;
}

static void settle_changed(GtkRange *range, gpointer data) {
    (void)range;
    settle_state *state = data;
    if (state->timer != 0) {
        g_source_remove(state->timer);
    }
    state->timer = g_timeout_add(state->delay_ms, settle_fire, state);
}

static void settle_free(gpointer data, GClosure *unused) {
    (void)unused;
    settle_state *state = data;
    if (state->timer != 0) {
        g_source_remove(state->timer);
    }
    ui_closure_free(state->closure, NULL);
    g_free(state);
}

void gesto_scale_connect_settled(void *scale, unsigned delay_ms, gesto_int_cb cb, void *ctx, gesto_release release) {
    settle_state *state = g_new0(settle_state, 1);
    state->closure = ui_closure_new(NULL, cb, ctx, release);
    state->range = GTK_RANGE(scale);
    state->delay_ms = delay_ms;
    g_signal_connect_data(scale, "value-changed", G_CALLBACK(settle_changed), state, settle_free, 0);
}

void *gesto_dropdown_new(const char *const *items, int count) {
    /* gtk_drop_down_new_from_strings wants a NULL-terminated array and copies the strings. */
    const char **terminated = g_new0(const char *, count + 1);
    for (int index = 0; index < count; index++) {
        terminated[index] = items[index];
    }
    GtkWidget *dropdown = gtk_drop_down_new_from_strings(terminated);
    g_free(terminated);
    gtk_widget_set_valign(dropdown, GTK_ALIGN_CENTER);
    return dropdown;
}

void gesto_dropdown_set_selected(void *dropdown, int index) {
    gtk_drop_down_set_selected(GTK_DROP_DOWN(dropdown), (guint)index);
}

static void dropdown_trampoline(GObject *object, GParamSpec *spec, gpointer data) {
    (void)spec;
    ui_closure *closure = data;
    closure->int_cb(closure->ctx, (int)gtk_drop_down_get_selected(GTK_DROP_DOWN(object)));
}

void gesto_dropdown_connect_selected(void *dropdown, gesto_int_cb cb, void *ctx, gesto_release release) {
    g_signal_connect_data(dropdown, "notify::selected", G_CALLBACK(dropdown_trampoline),
                          ui_closure_new(NULL, cb, ctx, release), ui_closure_free, 0);
}

static int rgba_to_rgb(const GdkRGBA *color) {
    int red = (int)(color->red * 255 + 0.5);
    int green = (int)(color->green * 255 + 0.5);
    int blue = (int)(color->blue * 255 + 0.5);
    return (red << 16) | (green << 8) | blue;
}

void *gesto_color_button_new(void) {
#if GTK_CHECK_VERSION(4, 10, 0)
    GtkColorDialog *dialog = gtk_color_dialog_new();
    gtk_color_dialog_set_with_alpha(dialog, FALSE);
    GtkWidget *button = gtk_color_dialog_button_new(dialog);
#else
    GtkWidget *button = gtk_color_button_new();
    gtk_color_chooser_set_use_alpha(GTK_COLOR_CHOOSER(button), FALSE);
#endif
    gtk_widget_set_valign(button, GTK_ALIGN_CENTER);
    return button;
}

void gesto_color_button_set_rgb(void *button, unsigned rgb) {
    GdkRGBA color = {
        ((rgb >> 16) & 0xFF) / 255.0f, ((rgb >> 8) & 0xFF) / 255.0f, (rgb & 0xFF) / 255.0f, 1.0f
    };
#if GTK_CHECK_VERSION(4, 10, 0)
    gtk_color_dialog_button_set_rgba(GTK_COLOR_DIALOG_BUTTON(button), &color);
#else
    gtk_color_chooser_set_rgba(GTK_COLOR_CHOOSER(button), &color);
#endif
}

#if GTK_CHECK_VERSION(4, 10, 0)
static void color_trampoline(GObject *object, GParamSpec *spec, gpointer data) {
    (void)spec;
    ui_closure *closure = data;
    closure->int_cb(closure->ctx, rgba_to_rgb(gtk_color_dialog_button_get_rgba(GTK_COLOR_DIALOG_BUTTON(object))));
}
#else
static void color_trampoline(GtkColorButton *button, gpointer data) {
    ui_closure *closure = data;
    GdkRGBA color;
    gtk_color_chooser_get_rgba(GTK_COLOR_CHOOSER(button), &color);
    closure->int_cb(closure->ctx, rgba_to_rgb(&color));
}
#endif

void gesto_color_button_connect_changed(void *button, gesto_int_cb cb, void *ctx, gesto_release release) {
#if GTK_CHECK_VERSION(4, 10, 0)
    const char *signal_name = "notify::rgba";
#else
    const char *signal_name = "color-set";
#endif
    g_signal_connect_data(button, signal_name, G_CALLBACK(color_trampoline),
                          ui_closure_new(NULL, cb, ctx, release), ui_closure_free, 0);
}

void *gesto_search_entry_new(const char *placeholder) {
    GtkWidget *entry = gtk_entry_new();
    gtk_entry_set_placeholder_text(GTK_ENTRY(entry), placeholder);
    gtk_entry_set_icon_from_icon_name(GTK_ENTRY(entry), GTK_ENTRY_ICON_PRIMARY, "edit-find-symbolic");
    gtk_widget_set_hexpand(entry, TRUE);
    return entry;
}

/* A plain single-line text field (no search icon) for dialogs, for example the search engine editor. */
void *gesto_entry_new(const char *placeholder) {
    GtkWidget *entry = gtk_entry_new();
    gtk_entry_set_placeholder_text(GTK_ENTRY(entry), placeholder);
    gtk_widget_set_hexpand(entry, TRUE);
    /* Enter presses the window's default button (`gesto_window_set_default_button`). */
    gtk_entry_set_activates_default(GTK_ENTRY(entry), TRUE);
    return entry;
}

void gesto_window_set_default_button(void *window, void *button) {
    gtk_window_set_default_widget(GTK_WINDOW(window), GTK_WIDGET(button));
}

void gesto_label_set_single_line(void *label) {
    gtk_label_set_wrap(GTK_LABEL(label), FALSE);
    gtk_label_set_single_line_mode(GTK_LABEL(label), TRUE);
    gtk_label_set_ellipsize(GTK_LABEL(label), PANGO_ELLIPSIZE_END);
    gtk_label_set_max_width_chars(GTK_LABEL(label), 40);
    gtk_widget_set_tooltip_text(GTK_WIDGET(label), gtk_label_get_text(GTK_LABEL(label)));
}

/* Owned by the entry: valid until the text changes. Copy it before the next main loop pass. */
const char *gesto_entry_get_text(void *entry) {
    return gtk_editable_get_text(GTK_EDITABLE(entry));
}

void gesto_entry_set_text(void *entry, const char *text) {
    gtk_editable_set_text(GTK_EDITABLE(entry), text);
}

static void search_trampoline(GtkEditable *editable, gpointer data) {
    ui_closure *closure = data;
    closure->text_cb(closure->ctx, gtk_editable_get_text(editable));
}

void gesto_search_entry_connect_changed(void *entry, gesto_text_cb cb, void *ctx, gesto_release release) {
    ui_closure *closure = ui_closure_new(NULL, NULL, ctx, release);
    closure->text_cb = cb;
    g_signal_connect_data(entry, "changed", G_CALLBACK(search_trampoline), closure, ui_closure_free, 0);
}

/* The preview keeps its state in the widget, freed with it. */
typedef struct {
    int box_x, box_y, box_width, box_height;
    int at_pointer;
    gboolean dragging;
    double offset_x, offset_y;
    ui_closure *drop;
} preview_state;

static void preview_state_free(gpointer data) {
    preview_state *state = data;
    if (state->drop != NULL) {
        ui_closure_free(state->drop, NULL);
    }
    g_free(state);
}

static void rounded_rectangle(cairo_t *cr, double x, double y, double width, double height, double radius) {
    cairo_new_sub_path(cr);
    cairo_arc(cr, x + width - radius, y + radius, radius, -G_PI / 2, 0);
    cairo_arc(cr, x + width - radius, y + height - radius, radius, 0, G_PI / 2);
    cairo_arc(cr, x + radius, y + height - radius, radius, G_PI / 2, G_PI);
    cairo_arc(cr, x + radius, y + radius, radius, G_PI, 3 * G_PI / 2);
    cairo_close_path(cr);
}

static void preview_draw(GtkDrawingArea *area, cairo_t *cr, int width, int height, gpointer data) {
    (void)area;
    preview_state *state = data;
    /* The mini screen: a neutral fill and border that work on a light and on a dark theme. */
    rounded_rectangle(cr, 0.5, 0.5, width - 1, height - 1, 8);
    cairo_set_source_rgba(cr, 0.5, 0.5, 0.5, 0.15);
    cairo_fill_preserve(cr);
    cairo_set_source_rgba(cr, 0.5, 0.5, 0.5, 0.6);
    cairo_set_line_width(cr, 1);
    cairo_stroke(cr);

    double x = state->box_x + (state->dragging ? state->offset_x : 0);
    double y = state->box_y + (state->dragging ? state->offset_y : 0);
    rounded_rectangle(cr, x, y, state->box_width, state->box_height, 4);
    cairo_set_source_rgba(cr, 0.21, 0.52, 0.89, 0.45);
    cairo_fill_preserve(cr);
    cairo_set_source_rgba(cr, 0.21, 0.52, 0.89, 0.9);
    cairo_stroke(cr);

    if (state->at_pointer) {
        /* A small pointer arrow in the box: "at the pointer" has no fixed place. */
        double center_x = x + state->box_width / 2.0 - 3;
        double center_y = y + state->box_height / 2.0 - 4;
        cairo_move_to(cr, center_x, center_y);
        cairo_line_to(cr, center_x, center_y + 9);
        cairo_line_to(cr, center_x + 2.5, center_y + 6.5);
        cairo_line_to(cr, center_x + 6, center_y + 6.5);
        cairo_close_path(cr);
        cairo_set_source_rgba(cr, 1, 1, 1, 0.95);
        cairo_fill(cr);
    }
}

static preview_state *preview_state_of(GtkWidget *widget) {
    return g_object_get_data(G_OBJECT(widget), "gesto-preview");
}

static void preview_drag_begin(GtkGestureDrag *gesture, double start_x, double start_y, gpointer data) {
    (void)gesture;
    GtkWidget *widget = data;
    preview_state *state = preview_state_of(widget);
    state->dragging = start_x >= state->box_x && start_x <= state->box_x + state->box_width &&
                      start_y >= state->box_y && start_y <= state->box_y + state->box_height;
    state->offset_x = 0;
    state->offset_y = 0;
}

static void preview_drag_update(GtkGestureDrag *gesture, double offset_x, double offset_y, gpointer data) {
    (void)gesture;
    GtkWidget *widget = data;
    preview_state *state = preview_state_of(widget);
    if (!state->dragging) {
        return;
    }
    state->offset_x = offset_x;
    state->offset_y = offset_y;
    gtk_widget_queue_draw(widget);
}

static void preview_drag_end(GtkGestureDrag *gesture, double offset_x, double offset_y, gpointer data) {
    (void)gesture;
    GtkWidget *widget = data;
    preview_state *state = preview_state_of(widget);
    if (!state->dragging) {
        return;
    }
    state->dragging = FALSE;
    state->offset_x = 0;
    state->offset_y = 0;
    gtk_widget_queue_draw(widget);
    if (state->drop != NULL && state->drop->point_cb != NULL) {
        state->drop->point_cb(state->drop->ctx, (int)(state->box_x + offset_x + 0.5), (int)(state->box_y + offset_y + 0.5));
    }
}

void *gesto_position_preview_new(int width, int height) {
    GtkWidget *area = gtk_drawing_area_new();
    gtk_drawing_area_set_content_width(GTK_DRAWING_AREA(area), width);
    gtk_drawing_area_set_content_height(GTK_DRAWING_AREA(area), height);
    gtk_widget_set_halign(area, GTK_ALIGN_CENTER);
    preview_state *state = g_new0(preview_state, 1);
    g_object_set_data_full(G_OBJECT(area), "gesto-preview", state, preview_state_free);
    gtk_drawing_area_set_draw_func(GTK_DRAWING_AREA(area), preview_draw, state, NULL);
    GtkGesture *drag = gtk_gesture_drag_new();
    g_signal_connect(drag, "drag-begin", G_CALLBACK(preview_drag_begin), area);
    g_signal_connect(drag, "drag-update", G_CALLBACK(preview_drag_update), area);
    g_signal_connect(drag, "drag-end", G_CALLBACK(preview_drag_end), area);
    gtk_widget_add_controller(area, GTK_EVENT_CONTROLLER(drag));
    return area;
}

void gesto_position_preview_set_box(void *preview, int x, int y, int width, int height, int at_pointer) {
    preview_state *state = preview_state_of(GTK_WIDGET(preview));
    state->box_x = x;
    state->box_y = y;
    state->box_width = width;
    state->box_height = height;
    state->at_pointer = at_pointer;
    gtk_widget_queue_draw(GTK_WIDGET(preview));
}

void gesto_position_preview_connect_drop(void *preview, gesto_point_cb cb, void *ctx, gesto_release release) {
    preview_state *state = preview_state_of(GTK_WIDGET(preview));
    if (state->drop != NULL) {
        ui_closure_free(state->drop, NULL);
    }
    state->drop = ui_closure_new(NULL, NULL, ctx, release);
    state->drop->point_cb = cb;
}

#endif

/* ---- Trigger recorder (issue #282) ----------------------------------------------------------------------- */

typedef struct {
    GtkWidget *window;
    GtkEventController *keys;
    GtkGesture *click;
    gesto_trigger_cb cb;
    void *context;
    gesto_release release;
    unsigned modifiers;
} trigger_capture;

/* Gesto's modifier bits: shift 1, control 2, alt 4, super 8. 16 marks AltGr as held (issue #345). */
#define GESTO_ALTGR_BIT 16

static unsigned trigger_modifier_bit(guint keyval) {
    switch (keyval) {
    case GDK_KEY_Shift_L: case GDK_KEY_Shift_R: return 1;
    case GDK_KEY_Control_L: case GDK_KEY_Control_R: return 2;
    case GDK_KEY_Alt_L: case GDK_KEY_Alt_R: case GDK_KEY_Meta_L: case GDK_KEY_Meta_R: return 4;
    case GDK_KEY_Super_L: case GDK_KEY_Super_R: return 8;
    default: return 0;
    }
}

static unsigned trigger_bits_from_state(GdkModifierType state) {
    unsigned bits = 0;
    if (state & GDK_SHIFT_MASK) bits |= 1;
    if (state & GDK_CONTROL_MASK) bits |= 2;
    if (state & GDK_ALT_MASK) bits |= 4;
    if (state & GDK_SUPER_MASK) bits |= 8;
    return bits;
}

static gboolean trigger_key_pressed(GtkEventControllerKey *controller, guint keyval, guint keycode,
                                    GdkModifierType state, gpointer data) {
    (void)controller;
    trigger_capture *capture = data;
    unsigned bit = trigger_modifier_bit(keyval);
    if (bit != 0) {
        capture->modifiers |= bit;
        capture->cb(capture->context, 2, 0, capture->modifiers, "");
        return TRUE;
    }
    /* GDK has no state bit for AltGr, so it is tracked here. The key itself is still reported: it may be a trigger. */
    if (keyval == GDK_KEY_ISO_Level3_Shift) capture->modifiers |= GESTO_ALTGR_BIT;
    unsigned modifiers = trigger_bits_from_state(state) | (capture->modifiers & GESTO_ALTGR_BIT);
    const char *name = gdk_keyval_name(gdk_keyval_to_upper(keyval));
    capture->cb(capture->context, 1, keycode, modifiers, name != NULL ? name : "");
    return TRUE;
}

static void trigger_key_released(GtkEventControllerKey *controller, guint keyval, guint keycode,
                                 GdkModifierType state, gpointer data) {
    (void)controller;
    (void)keycode;
    (void)state;
    trigger_capture *capture = data;
    if (keyval == GDK_KEY_ISO_Level3_Shift) capture->modifiers &= ~GESTO_ALTGR_BIT;
    unsigned bit = trigger_modifier_bit(keyval);
    if (bit != 0) {
        capture->modifiers &= ~bit;
        capture->cb(capture->context, 2, 0, capture->modifiers, "");
    }
}

static void trigger_click_pressed(GtkGestureClick *gesture, int n_press, double x, double y, gpointer data) {
    (void)n_press;
    (void)x;
    (void)y;
    trigger_capture *capture = data;
    guint button = gtk_gesture_single_get_current_button(GTK_GESTURE_SINGLE(gesture));
    GdkModifierType state = gtk_event_controller_get_current_event_state(GTK_EVENT_CONTROLLER(gesture));
    unsigned modifiers = trigger_bits_from_state(state);
    if (button == GDK_BUTTON_PRIMARY && modifiers == 0) {
        /* A plain left click is never a trigger: it goes on to the recorder's own "Abbrechen" button. */
        gtk_gesture_set_state(GTK_GESTURE(gesture), GTK_EVENT_SEQUENCE_DENIED);
    }
    capture->cb(capture->context, 0, button, modifiers, "");
}

static void trigger_capture_free(trigger_capture *capture) {
    if (capture->release != NULL) {
        capture->release(capture->context);
    }
    g_free(capture);
}

static void trigger_capture_window_gone(gpointer data, GObject *window) {
    (void)window;
    trigger_capture_free(data);
}

void *gesto_trigger_capture_start(void *window, gesto_trigger_cb cb, void *context, gesto_release release) {
    trigger_capture *capture = g_new0(trigger_capture, 1);
    capture->window = GTK_WIDGET(window);
    capture->cb = cb;
    capture->context = context;
    capture->release = release;

    capture->keys = gtk_event_controller_key_new();
    gtk_event_controller_set_propagation_phase(capture->keys, GTK_PHASE_CAPTURE);
    g_signal_connect(capture->keys, "key-pressed", G_CALLBACK(trigger_key_pressed), capture);
    g_signal_connect(capture->keys, "key-released", G_CALLBACK(trigger_key_released), capture);
    gtk_widget_add_controller(capture->window, capture->keys);

    capture->click = GTK_GESTURE(gtk_gesture_click_new());
    gtk_gesture_single_set_button(GTK_GESTURE_SINGLE(capture->click), 0);
    gtk_event_controller_set_propagation_phase(GTK_EVENT_CONTROLLER(capture->click), GTK_PHASE_CAPTURE);
    g_signal_connect(capture->click, "pressed", G_CALLBACK(trigger_click_pressed), capture);
    gtk_widget_add_controller(capture->window, GTK_EVENT_CONTROLLER(capture->click));
    /* A window that closes while recording releases the capture; its controllers go with it. */
    g_object_weak_ref(G_OBJECT(capture->window), trigger_capture_window_gone, capture);
    return capture;
}

void gesto_trigger_capture_stop(void *token) {
    trigger_capture *capture = token;
    if (capture == NULL) return;
    gtk_widget_remove_controller(capture->window, capture->keys);
    gtk_widget_remove_controller(capture->window, GTK_EVENT_CONTROLLER(capture->click));
    g_object_weak_unref(G_OBJECT(capture->window), trigger_capture_window_gone, capture);
    trigger_capture_free(capture);
}

