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

void gesto_widget_set_sensitive(void *widget, int sensitive) {
    gtk_widget_set_sensitive(GTK_WIDGET(widget), sensitive != 0);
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

void *gesto_button_new(const char *label) {
    GtkWidget *button = gtk_button_new_with_label(label);
    gtk_widget_set_valign(button, GTK_ALIGN_CENTER);
    return button;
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

#endif
