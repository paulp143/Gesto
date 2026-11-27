#ifndef CLINUXINPUT_H
#define CLINUXINPUT_H

/*
 * Kernel input headers for Swift (evdev and uinput). The content exists on Linux only, so the module
 * is empty on macOS and the package still builds there.
 *
 * Swift cannot import function-like macros such as EVIOCGRAB, EVIOCGBIT(type, len) or UI_SET_EVBIT,
 * so every ioctl Gesto needs is wrapped in a static inline function. Plain integer macros
 * (EV_KEY, BTN_RIGHT, KEY_W, ...) import into Swift directly.
 */
#if defined(__linux__)

#include <linux/input.h>
#include <linux/uinput.h>
#include <poll.h>
#include <string.h>
#include <sys/inotify.h>
#include <sys/ioctl.h>
#include <time.h>

static inline int gesto_evdev_grab(int fd, int grab) { return ioctl(fd, EVIOCGRAB, grab); }
static inline int gesto_evdev_get_bits(int fd, unsigned int type, void *bits, unsigned int length) { return ioctl(fd, EVIOCGBIT(type, length), bits); }
static inline int gesto_evdev_get_properties(int fd, void *bits, unsigned int length) { return ioctl(fd, EVIOCGPROP(length), bits); }
static inline int gesto_evdev_get_keys(int fd, void *bits, unsigned int length) { return ioctl(fd, EVIOCGKEY(length), bits); }
static inline int gesto_evdev_get_name(int fd, char *name, unsigned int length) { return ioctl(fd, EVIOCGNAME(length), name); }
static inline int gesto_evdev_get_id(int fd, struct input_id *id) { return ioctl(fd, EVIOCGID, id); }
static inline int gesto_evdev_set_clock(int fd, int clockID) { return ioctl(fd, EVIOCSCLOCKID, &clockID); }

static inline int gesto_uinput_enable_event_type(int fd, int type) { return ioctl(fd, UI_SET_EVBIT, type); }
static inline int gesto_uinput_enable_key(int fd, int code) { return ioctl(fd, UI_SET_KEYBIT, code); }
static inline int gesto_uinput_enable_relative_axis(int fd, int code) { return ioctl(fd, UI_SET_RELBIT, code); }
static inline int gesto_uinput_enable_misc(int fd, int code) { return ioctl(fd, UI_SET_MSCBIT, code); }
static inline int gesto_uinput_enable_property(int fd, int code) { return ioctl(fd, UI_SET_PROPBIT, code); }

static inline int gesto_uinput_setup(int fd, const char *name, unsigned short bus, unsigned short vendor, unsigned short product, unsigned short version) {
    struct uinput_setup setup;
    memset(&setup, 0, sizeof setup);
    setup.id.bustype = bus;
    setup.id.vendor = vendor;
    setup.id.product = product;
    setup.id.version = version;
    strncpy(setup.name, name, UINPUT_MAX_NAME_SIZE - 1);
    return ioctl(fd, UI_DEV_SETUP, &setup);
}

static inline int gesto_uinput_create(int fd) { return ioctl(fd, UI_DEV_CREATE); }
static inline int gesto_uinput_destroy(int fd) { return ioctl(fd, UI_DEV_DESTROY); }

/* Request numbers and sizes, exposed so tests can pin them. */
static inline unsigned long gesto_request_evdev_grab(void) { return EVIOCGRAB; }
static inline unsigned long gesto_request_uinput_set_evbit(void) { return UI_SET_EVBIT; }
static inline unsigned long gesto_request_uinput_dev_setup(void) { return UI_DEV_SETUP; }
static inline unsigned long gesto_request_uinput_dev_create(void) { return UI_DEV_CREATE; }
static inline unsigned long gesto_input_event_size(void) { return sizeof(struct input_event); }

#endif /* __linux__ */
#endif /* CLINUXINPUT_H */
