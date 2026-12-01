#if defined(__linux__)

#include <gdk/x11/gdkx.h>
#include <glib.h>
#include <gtk/gtk.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <X11/Xlib.h>

#include "CGestoGtk.h"

/*
 * Developer probe for the trail window (issue #177). It draws three rounds of eight seconds with the real
 * gesto_trail_* functions, so the window can be checked on a test machine (compositing manager, click
 * through, stacking, HiDPI, several monitors) before the daemon and the agent depend on it.
 * Not part of the packages; removed once the trail is wired into the agent.
 *
 * Usage: gesto-trail-probe [width 1...32] [colour RRGGBB without #]
 * The timer below exists only in this probe; the product draws on messages from the daemon.
 */

#define ROUNDS 3
#define DRAW_TICKS 500  /* 8 s at 16 ms */
#define PAUSE_TICKS 125 /* 2 s at 16 ms */

typedef enum { PHASE_PAUSE, PHASE_DRAW } probe_phase;

static GMainLoop *loop = NULL;
static probe_phase phase = PHASE_PAUSE;
static int round_number = 0;
static int ticks = 0;

static void pointer_now(int *x, int *y) {
    Display *display = gdk_x11_display_get_xdisplay(gdk_display_get_default());
    Window root_return;
    Window child_return;
    int window_x;
    int window_y;
    unsigned int mask;
    *x = 0;
    *y = 0;
    XQueryPointer(display, DefaultRootWindow(display), &root_return, &child_return, x, y, &window_x, &window_y, &mask);
}

static void begin_round(void) {
    round_number++;
    printf("round %d: draw with the mouse for 8 s\n", round_number);
    int x;
    int y;
    pointer_now(&x, &y);
    gesto_trail_begin(x, y);
    printf("compositor: %s\n", gesto_trail_has_compositor() ? "yes" : "no");
    fflush(stdout);
    gesto_trail_show();
    phase = PHASE_DRAW;
    ticks = 0;
}

static gboolean tick(gpointer unused) {
    (void)unused;
    ticks++;
    if (phase == PHASE_DRAW) {
        gesto_trail_point();
        if (ticks >= DRAW_TICKS) {
            gesto_trail_hide();
            phase = PHASE_PAUSE;
            ticks = 0;
            if (round_number >= ROUNDS) {
                printf("done\n");
                fflush(stdout);
                g_main_loop_quit(loop);
                return G_SOURCE_REMOVE;
            }
        }
        return G_SOURCE_CONTINUE;
    }
    if (ticks >= PAUSE_TICKS) {
        begin_round();
    }
    return G_SOURCE_CONTINUE;
}

int main(int argc, char **argv) {
    /* Under Wayland the trail works through XWayland, like the agent. Do not override a choice. */
    setenv("GDK_BACKEND", "x11", 0);
    if (!gesto_init()) {
        printf("trail: no usable display\n");
        return 1;
    }
    if (!gesto_trail_init()) {
        printf("trail: unavailable (no X11, XShape or 32-bit visual)\n");
        return 1;
    }
    int width = 4;
    unsigned rgb = 0x3584E4;
    if (argc > 1) {
        width = atoi(argv[1]);
    }
    if (argc > 2) {
        rgb = (unsigned)strtoul(argv[2], NULL, 16);
    }
    gesto_trail_set_style(width, rgb, 850);
    loop = g_main_loop_new(NULL, FALSE);
    begin_round();
    g_timeout_add(16, tick, NULL);
    g_main_loop_run(loop);
    g_main_loop_unref(loop);
    return 0;
}

#else

int main(void) {
    return 0;
}

#endif
