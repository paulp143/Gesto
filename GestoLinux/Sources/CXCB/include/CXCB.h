// libxcb for the X11 active-app observer (issue #169). Empty on other platforms.
#ifndef CXCB_H
#define CXCB_H
#if defined(__linux__)
#include <xcb/xcb.h>
#include <xcb/xinput.h>
#endif
#endif
