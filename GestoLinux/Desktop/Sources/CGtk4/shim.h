#ifndef CGTK4_SHIM_H
#define CGTK4_SHIM_H

/*
 * GTK 4 for the Linux desktop processes (issue #172): only gesto-settings imports it from Swift, and
 * the C target CGestoGtk includes it. The content exists on Linux only.
 */
#if defined(__linux__)
#include <gtk/gtk.h>
#include <gdk/x11/gdkx.h>
#include <glib-unix.h>
#endif

#endif
