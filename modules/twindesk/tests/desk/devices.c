// SPDX-License-Identifier: GPL-3.0-or-later
// A keyboard, a mouse and a touchpad for one sandboxed computer, and its uinput.
//
//   devices LAYOUT                  its keyboard layout, such as us or de
//
// What the hand does comes as lines on the standard input:
//   mouse DX DY     one report of the mouse
//   pad DX DY       one report of a finger, in mm; `pad up` lifts it
//   key CODE 0|1    button CODE 0|1
// It goes to every program that opened the device and, unless one of them has grabbed it, to the
// compositor, with libinput's acceleration for that kind of device: this is what lets the real
// pointer and the one a program works out for itself drift apart.
#define _GNU_SOURCE
#include <errno.h>
#include <linux/input.h>
#include <math.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>
#include <wayland-client.h>
#include <xkbcommon/xkbcommon.h>
#include "virtual-keyboard.h"
#include "virtual-pointer.h"

enum { NONE, KEYBOARD, MOUSE, PAD, UINPUT };
static struct { int fd, kind, grab, absolute, x, y; } open_[64];
static int count;
static struct wl_display *display;
static struct wl_seat *seat;
static struct zwlr_virtual_pointer_manager_v1 *pointers;
static struct zwp_virtual_keyboard_manager_v1 *keyboards;
static struct zwlr_virtual_pointer_v1 *pointer;
static struct zwp_virtual_keyboard_v1 *keyboard;
static struct xkb_state *state;

static void global(void *data, struct wl_registry *r, uint32_t name, const char *is, uint32_t version) {
    if (!strcmp(is, wl_seat_interface.name)) seat = wl_registry_bind(r, name, &wl_seat_interface, 1);
    if (!strcmp(is, zwlr_virtual_pointer_manager_v1_interface.name))
        pointers = wl_registry_bind(r, name, &zwlr_virtual_pointer_manager_v1_interface, 1);
    if (!strcmp(is, zwp_virtual_keyboard_manager_v1_interface.name))
        keyboards = wl_registry_bind(r, name, &zwp_virtual_keyboard_manager_v1_interface, 1);
}
static void removed(void *data, struct wl_registry *r, uint32_t name) {}
static const struct wl_registry_listener listener = {global, removed};

static void fail(const char *what) {
    fprintf(stderr, "devices: %s (%s)\n", what, strerror(errno));
    exit(1);
}
static double ms(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1e3 + t.tv_nsec / 1e6;
}

static void press(int code, int down) { // a key, for the compositor
    if (down == 2) return;
    zwp_virtual_keyboard_v1_key(keyboard, ms(), code, down);
    if (xkb_state_update_key(state, code + 8, down ? XKB_KEY_DOWN : XKB_KEY_UP))
        zwp_virtual_keyboard_v1_modifiers(keyboard, xkb_state_serialize_mods(state, XKB_STATE_MODS_DEPRESSED),
            xkb_state_serialize_mods(state, XKB_STATE_MODS_LATCHED), xkb_state_serialize_mods(state, XKB_STATE_MODS_LOCKED),
            xkb_state_serialize_layout(state, XKB_STATE_LAYOUT_EFFECTIVE));
}
static void button(int code, int down) {
    zwlr_virtual_pointer_v1_button(pointer, ms(), code, down);
    zwlr_virtual_pointer_v1_frame(pointer);
}

// Speed over the last reports, as libinput's trackers do it
static double speed(double way) {
    static double at[8], len[8];
    static int n;
    const double now = ms();
    at[n % 8] = now, len[n % 8] = way, n++;
    double sum = 0, span = 0;
    for (int k = 1; k < 8 && k < n; k++) {
        const int cur = (n - k) % 8, before = (n - k - 1) % 8;
        if (now - at[before] > 50) break;
        sum += len[cur], span = now - at[before];
    }
    return span > 0 ? sum / span : way / 8;
}
// libinput filter-linear.c at speed 0: units per ms
static double mouse_factor(double v) {
    const double f = v < .07 ? 10 * v + .3 : v < .4 ? 1 : 1 + 1.1 * (v - .4);
    return fmin(f, 2);
}
// libinput filter-touchpad.c at speed 0: mm per ms, to pixels per mm
static double pad_factor(double v) {
    v *= 1000;
    const double f = v < 7 ? fmin(.9, .1 * v + .3) : v < 130 ? .9 : .0025 * (fmin(v, 520) - 130) + .9;
    return f * .2968 * 1000 / 25.4;
}

static int grabbed(int kind) {
    for (int i = 0; i < count; i++)
        if (open_[i].kind == kind && open_[i].grab) return 1;
    return 0;
}
static struct input_event batch[8];
static int filled;
static void add(int type, int code, int value) {
    struct timespec t;
    clock_gettime(CLOCK_REALTIME, &t);
    batch[filled++] = (struct input_event){.input_event_sec = t.tv_sec, .input_event_usec = t.tv_nsec / 1000,
                                           .type = type, .code = code, .value = value};
}
static void tell(int kind) {
    add(EV_SYN, SYN_REPORT, 0);
    for (int i = 0; i < count; i++)
        if (open_[i].kind == kind) send(open_[i].fd, batch, filled * sizeof *batch, MSG_DONTWAIT | MSG_NOSIGNAL);
    filled = 0;
}

static void hand(char *line) {
    static double fx = 2000, fy = 1200, restx, resty;
    static int touching;
    double dx, dy;
    int code, value;
    if (sscanf(line, "mouse %lf %lf", &dx, &dy) == 2) {
        dx = round(dx), dy = round(dy);
        const double f = mouse_factor(speed(hypot(dx, dy)));
        if (!grabbed(MOUSE)) {
            zwlr_virtual_pointer_v1_motion(pointer, ms(), wl_fixed_from_double(dx * f), wl_fixed_from_double(dy * f));
            zwlr_virtual_pointer_v1_frame(pointer);
        }
        if (dx) add(EV_REL, REL_X, dx);
        if (dy) add(EV_REL, REL_Y, dy);
        tell(MOUSE);
    } else if (!strncmp(line, "pad up", 6)) {
        if (touching) add(EV_KEY, BTN_TOUCH, 0), add(EV_KEY, BTN_TOOL_FINGER, 0), tell(PAD);
        touching = 0;
    } else if (sscanf(line, "pad %lf %lf", &dx, &dy) == 2) {
        if (!touching) {
            // Set down where there is room for the way to go
            fx = dx > 0 ? 200 : dx < 0 ? 3800 : 2000, fy = dy > 0 ? 200 : dy < 0 ? 2200 : 1200, restx = resty = 0;
            add(EV_KEY, BTN_TOUCH, 1), add(EV_KEY, BTN_TOOL_FINGER, 1);
        } else {
            const double sx = round(dx * 40 + restx), sy = round(dy * 40 + resty);
            restx += dx * 40 - sx, resty += dy * 40 - sy, fx += sx, fy += sy;
            dx = sx / 40, dy = sy / 40;
            const double f = pad_factor(speed(hypot(dx, dy)));
            if (!grabbed(PAD)) {
                zwlr_virtual_pointer_v1_motion(pointer, ms(), wl_fixed_from_double(dx * f), wl_fixed_from_double(dy * f));
                zwlr_virtual_pointer_v1_frame(pointer);
            }
        }
        touching = 1;
        add(EV_ABS, ABS_X, fx), add(EV_ABS, ABS_Y, fy);
        tell(PAD);
    } else if (sscanf(line, "key %d %d", &code, &value) == 2) {
        if (!grabbed(KEYBOARD)) press(code, value);
        add(EV_KEY, code, value), tell(KEYBOARD);
    } else if (sscanf(line, "button %d %d", &code, &value) == 2) {
        if (!grabbed(MOUSE)) button(code, value);
        add(EV_KEY, code, value), tell(MOUSE);
    }
}

// What a program wrote to its uinput device
static void injected(int i, const struct input_event *e) {
    static double dx, dy;
    if (e->type == EV_KEY) {
        if (e->code >= BTN_MOUSE) button(e->code, e->value);
        else press(e->code, e->value);
    } else if (e->type == EV_ABS) {
        if (e->code == ABS_X) open_[i].x = e->value; else open_[i].y = e->value;
    } else if (e->type == EV_REL) {
        if (e->code == REL_X) dx += e->value;
        else if (e->code == REL_Y) dy += e->value;
        else if (e->code == REL_WHEEL) {
            zwlr_virtual_pointer_v1_axis_source(pointer, WL_POINTER_AXIS_SOURCE_WHEEL);
            zwlr_virtual_pointer_v1_axis_discrete(pointer, ms(), 0, wl_fixed_from_int(-15 * e->value), -e->value);
            zwlr_virtual_pointer_v1_frame(pointer);
        }
    } else if (e->type == EV_SYN) {
        if (open_[i].absolute) {
            // Hyprland spreads an absolute device over all the monitors
            zwlr_virtual_pointer_v1_motion_absolute(pointer, ms(), open_[i].x, open_[i].y, 65535, 65535);
            zwlr_virtual_pointer_v1_frame(pointer);
        } else if (dx || dy) {
            zwlr_virtual_pointer_v1_motion(pointer, ms(), wl_fixed_from_double(dx), wl_fixed_from_double(dy));
            zwlr_virtual_pointer_v1_frame(pointer);
            dx = dy = 0;
        }
    }
}

static int listen_on(const char *name) {
    struct sockaddr_un at = {.sun_family = AF_UNIX};
    snprintf(at.sun_path, sizeof at.sun_path, "%s/%s", getenv("XDG_RUNTIME_DIR"), name);
    unlink(at.sun_path);
    const int fd = socket(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0);
    if (fd < 0 || bind(fd, (struct sockaddr *)&at, sizeof at) || listen(fd, 16)) fail(name);
    return fd;
}

int main(int argc, char **argv) {
    if (argc != 2) fail("usage: devices LAYOUT");
    display = wl_display_connect(NULL);
    if (!display) fail("no compositor");
    wl_registry_add_listener(wl_display_get_registry(display), &listener, NULL);
    wl_display_roundtrip(display);
    if (!seat || !pointers || !keyboards) fail("the compositor lacks a virtual device protocol");
    pointer = zwlr_virtual_pointer_manager_v1_create_virtual_pointer(pointers, seat);
    keyboard = zwp_virtual_keyboard_manager_v1_create_virtual_keyboard(keyboards, seat);
    struct xkb_keymap *map = xkb_keymap_new_from_names(xkb_context_new(0), &(struct xkb_rule_names){.layout = argv[1]}, 0);
    if (!map) fail("no such layout");
    state = xkb_state_new(map);
    const char *text = xkb_keymap_get_as_string(map, XKB_KEYMAP_FORMAT_TEXT_V1);
    const int mem = memfd_create("keymap", MFD_CLOEXEC);
    if (write(mem, text, strlen(text) + 1) < 0) fail("keymap");
    zwp_virtual_keyboard_v1_keymap(keyboard, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, mem, strlen(text) + 1);
    wl_display_roundtrip(display);
    const int programs = listen_on("fake-input");
    puts("ready");
    fflush(stdout);

    for (;;) {
        struct pollfd p[67] = {{programs, POLLIN, 0}, {0, POLLIN, 0}, {wl_display_get_fd(display), POLLIN, 0}};
        for (int i = 0; i < count; i++) p[3 + i] = (struct pollfd){open_[i].fd, POLLIN, 0};
        wl_display_dispatch_pending(display);
        wl_display_flush(display);
        const int had = count;
        if (poll(p, 3 + had, -1) < 0) continue;
        if (p[2].revents && wl_display_dispatch(display) < 0) return 0; // the compositor went away
        for (int i = had - 1; i >= 0; i--) {
            if (!p[3 + i].revents) continue;
            _Alignas(struct input_event) char buf[64 * sizeof(struct input_event)];
            const ssize_t n = recv(open_[i].fd, buf, sizeof buf, 0);
            if (n <= 0) close(open_[i].fd), open_[i] = open_[--count];
            else if (n == 2 && buf[0] == 'O') open_[i].kind = buf[1];
            else if (n == 2 && buf[0] == 'A') open_[i].absolute = buf[1];
            else if (n == 2 && buf[0] == 'G') open_[i].grab = buf[1];
            else for (size_t k = 0; k < n / sizeof(struct input_event); k++) injected(i, (struct input_event *)buf + k);
        }
        if (p[0].revents && count < 64) {
            const int fd = accept4(programs, NULL, NULL, SOCK_CLOEXEC);
            if (fd >= 0) memset(&open_[count], 0, sizeof *open_), open_[count++].fd = fd;
        }
        if (p[1].revents) {
            static char lines[4096];
            static size_t have;
            const ssize_t n = read(0, lines + have, sizeof lines - 1 - have);
            if (n <= 0) return 0;
            have += n, lines[have] = 0;
            char *from = lines;
            for (char *end; (end = strchr(from, '\n')); from = end + 1) *end = 0, hand(from);
            have = strlen(from);
            memmove(lines, from, have);
        }
    }
}
