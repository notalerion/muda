// Moves the pointer like a hand would: shake SECONDS WIDTH
//   shake 1.5 300   back and forth over 300 px, six times a second
//   shake 1.5 0     a slow straight line, which must not count as shaking
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <wayland-client.h>
#include "virtual-pointer.h"

static struct zwlr_virtual_pointer_manager_v1 *manager;

static void global(void *data, struct wl_registry *registry, uint32_t name, const char *interface, uint32_t version) {
    if (!strcmp(interface, zwlr_virtual_pointer_manager_v1_interface.name))
        manager = wl_registry_bind(registry, name, &zwlr_virtual_pointer_manager_v1_interface, 1);
}
static void removed(void *data, struct wl_registry *registry, uint32_t name) {}
static const struct wl_registry_listener listener = {global, removed};

int main(int argc, char **argv) {
    const double seconds = argc > 1 ? atof(argv[1]) : 1.5, width = argc > 2 ? atof(argv[2]) : 300;
    struct wl_display *display = wl_display_connect(NULL);
    if (!display)
        return 1;
    wl_registry_add_listener(wl_display_get_registry(display), &listener, NULL);
    wl_display_roundtrip(display);
    if (!manager) {
        fputs("shake: no virtual pointer support\n", stderr);
        return 1;
    }
    struct zwlr_virtual_pointer_v1 *pointer = zwlr_virtual_pointer_manager_v1_create_virtual_pointer(manager, NULL);
    zwlr_virtual_pointer_v1_motion_absolute(pointer, 0, 960, 540, 1920, 1080);
    zwlr_virtual_pointer_v1_frame(pointer);
    wl_display_roundtrip(display);

    const int step = 8, per_stroke = 10; // ms, events
    for (int i = 0; i < seconds * 1000 / step; i++) {
        const double dx = width > 0 ? ((i / per_stroke) % 2 ? -width : width) / per_stroke : 0.5;
        zwlr_virtual_pointer_v1_motion(pointer, i * step, wl_fixed_from_double(dx), 0);
        zwlr_virtual_pointer_v1_frame(pointer);
        wl_display_flush(display);
        nanosleep(&(struct timespec){.tv_nsec = step * 1000000L}, NULL);
    }
    wl_display_roundtrip(display);
    return 0;
}
