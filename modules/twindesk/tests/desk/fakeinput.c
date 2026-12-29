// SPDX-License-Identifier: GPL-3.0-or-later
// Preloaded into TwinDesk in the sandbox: /dev/input/event* and /dev/uinput become connections to
// `devices`, which plays the part of the kernel. A real uinput device cannot be fenced in: every
// compositor of the machine would see it, the owner's too.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <linux/uinput.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

enum { NONE, KEYBOARD, MOUSE, PAD, UINPUT };
static unsigned char kind[4096];

static int attach(const char *path, int flags) {
    int k = NONE;
    if (!strcmp(path, "/dev/uinput")) k = UINPUT;
    else if (!strcmp(path, "/dev/input/event0")) k = KEYBOARD;
    else if (!strcmp(path, "/dev/input/event1")) k = MOUSE;
    else if (!strcmp(path, "/dev/input/event2")) k = PAD;
    if (!k) return -2;
    struct sockaddr_un to = {.sun_family = AF_UNIX};
    snprintf(to.sun_path, sizeof to.sun_path, "%s/fake-input", getenv("XDG_RUNTIME_DIR"));
    const int fd = socket(AF_UNIX, SOCK_SEQPACKET | (flags & O_CLOEXEC ? SOCK_CLOEXEC : 0), 0);
    if (fd < 0) return -1;
    const char hello[2] = {'O', (char)k};
    if (fd >= 4096 || connect(fd, (struct sockaddr *)&to, sizeof to) || write(fd, hello, 2) != 2) {
        close(fd);
        errno = ENODEV;
        return -1;
    }
    if (flags & O_NONBLOCK) fcntl(fd, F_SETFL, O_NONBLOCK);
    kind[fd] = k;
    return fd;
}

#define OPEN(name)                                                         \
    int name(const char *path, int flags, ...) {                           \
        static int (*real)(const char *, int, ...);                        \
        if (!real) real = dlsym(RTLD_NEXT, #name);                         \
        va_list ap;                                                        \
        va_start(ap, flags);                                               \
        const int mode = flags & (O_CREAT | O_TMPFILE) ? va_arg(ap, int) : 0; \
        va_end(ap);                                                        \
        const int fd = !strncmp(path, "/dev/", 5) ? attach(path, flags) : -2; \
        return fd == -2 ? real(path, flags, mode) : fd;                    \
    }
OPEN(open)
OPEN(open64)

int close(int fd) {
    static int (*real)(int);
    if (!real) real = dlsym(RTLD_NEXT, "close");
    if (fd >= 0 && fd < 4096) kind[fd] = NONE;
    return real(fd);
}

static void bit(unsigned char *to, size_t size, int n) {
    if ((size_t)n / 8 < size) to[n / 8] |= 1 << n % 8;
}

int ioctl(int fd, unsigned long what, ...) {
    static int (*real)(int, unsigned long, ...);
    if (!real) real = dlsym(RTLD_NEXT, "ioctl");
    va_list ap;
    va_start(ap, what);
    void *arg = va_arg(ap, void *);
    va_end(ap);
    const int k = fd >= 0 && fd < 4096 ? kind[fd] : NONE;
    if (!k) return real(fd, what, arg);
    const unsigned nr = _IOC_NR(what), size = _IOC_SIZE(what);
    if (k == UINPUT) {
        if (what == UI_DEV_SETUP) {
            const char absolute[2] = {'A', strstr(((struct uinput_setup *)arg)->name, "pointer") != NULL};
            return write(fd, absolute, 2) == 2 ? 0 : -1;
        }
        return 0;
    }
    if (what == EVIOCGRAB) {
        const char grab[2] = {'G', arg != NULL};
        return write(fd, grab, 2) == 2 ? 0 : -1;
    }
    if (nr == _IOC_NR(EVIOCGNAME(0)))
        return snprintf(arg, size, "Test %s", k == KEYBOARD ? "keyboard" : k == MOUSE ? "mouse" : "touchpad");
    if (nr >= 0x20 && nr < 0x40) {
        unsigned char *bits = arg;
        memset(bits, 0, size);
        const int type = nr - 0x20;
        if (type == 0) {
            bit(bits, size, EV_KEY);
            if (k == MOUSE) bit(bits, size, EV_REL);
            if (k == PAD) bit(bits, size, EV_ABS);
        } else if (type == EV_KEY) {
            if (k == KEYBOARD) for (int i = 1; i < 128; i++) bit(bits, size, i);
            else bit(bits, size, BTN_LEFT), bit(bits, size, BTN_RIGHT);
            if (k == PAD) bit(bits, size, BTN_TOOL_FINGER), bit(bits, size, BTN_TOUCH), bit(bits, size, BTN_TOOL_DOUBLETAP);
        } else if (type == EV_REL && k == MOUSE) {
            bit(bits, size, REL_X), bit(bits, size, REL_Y), bit(bits, size, REL_WHEEL);
        } else if (type == EV_ABS && k == PAD) {
            bit(bits, size, ABS_X), bit(bits, size, ABS_Y);
        }
        return size;
    }
    if (nr >= 0x40 && nr < 0x80 && k == PAD) {
        // 100 x 60 mm, 40 steps per mm, as common touchpads
        *(struct input_absinfo *)arg = (struct input_absinfo){.maximum = nr == 0x40 + ABS_X ? 4000 : 2400, .resolution = 40};
        return nr == 0x40 + ABS_X || nr == 0x40 + ABS_Y ? 0 : (errno = EINVAL, -1);
    }
    errno = EINVAL;
    return -1;
}
