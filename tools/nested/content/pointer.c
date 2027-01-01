// The mouse behind tools/nested/pointer, where the steps are described: pointer WIDTH HEIGHT STEP...
#include <errno.h>
#include <linux/input-event-codes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#include <wayland-client.h>
#include "virtual-pointer.h"

static struct zwlr_virtual_pointer_manager_v1 *manager;
static struct zwlr_virtual_pointer_v1 *pointer;
static struct wl_display *display;
static int width, height, x, y;
static char **step;

static void global(void *data, struct wl_registry *registry, uint32_t name, const char *interface, uint32_t version) {
    if (!strcmp(interface, zwlr_virtual_pointer_manager_v1_interface.name))
        manager = wl_registry_bind(registry, name, &zwlr_virtual_pointer_manager_v1_interface, 1);
}
static void removed(void *data, struct wl_registry *registry, uint32_t name) {}
static const struct wl_registry_listener listener = {global, removed};

static void fail(const char *what, const char *arg) {
    fprintf(stderr, "pointer: %s%s\n", what, arg ? arg : "");
    exit(2);
}

static uint32_t now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1000 + t.tv_nsec / 1000000;
}

static void pause_ms(int ms) {
    struct timespec left = {ms / 1000, ms % 1000 * 1000000L};
    while (nanosleep(&left, &left) && errno == EINTR) {}
}

static void send_frame(void) {
    zwlr_virtual_pointer_v1_frame(pointer);
    if (wl_display_roundtrip(display) < 0)
        fail("the compositor closed the connection", NULL);
}

static int number(void) {
    char *end;
    if (!*step)
        fail("a number is missing at the end", NULL);
    const long value = strtol(*step, &end, 10);
    if (end == *step || *end)
        fail("not a whole number: ", *step);
    step++;
    return value;
}

static void place(int to_x, int to_y) {
    x = to_x;
    y = to_y;
    // The middle of the pixel: its edge can be rounded into the neighbour
    zwlr_virtual_pointer_v1_motion_absolute(pointer, now(), x * 2 + 1, y * 2 + 1, width * 2, height * 2);
    send_frame();
}

static void target(int *to_x, int *to_y) {
    *to_x = number();
    *to_y = number();
    if (*to_x < 0 || *to_y < 0 || *to_x >= width || *to_y >= height)
        fail("outside the desktop: ", step[-2]);
}

static void glide(int to_x, int to_y) {
    const int from_x = x, from_y = y, parts = 25;
    for (int i = 1; i <= parts; i++) {
        place(from_x + (to_x - from_x) * i / parts, from_y + (to_y - from_y) * i / parts);
        pause_ms(10);
    }
}

static int button(void) {
    static const struct { const char *name; int code; } buttons[] = {{"left", BTN_LEFT}, {"right", BTN_RIGHT}, {"middle", BTN_MIDDLE}};
    for (int i = 0; *step && i < 3; i++)
        if (!strcmp(*step, buttons[i].name)) {
            step++;
            return buttons[i].code;
        }
    return BTN_LEFT;
}

static void press(int code, int down) {
    zwlr_virtual_pointer_v1_button(pointer, now(), code, down);
    send_frame();
    pause_ms(50);
}

static void wheel(int axis, int notches) {
    const int way = notches < 0 ? -1 : 1;
    for (int i = 0; i < abs(notches); i++) {
        zwlr_virtual_pointer_v1_axis_source(pointer, WL_POINTER_AXIS_SOURCE_WHEEL);
        zwlr_virtual_pointer_v1_axis_discrete(pointer, now(), axis, wl_fixed_from_int(15 * way), way);
        send_frame();
        pause_ms(30);
    }
}

static void run(char *const argv[]) {
    const pid_t child = fork();
    if (!child) {
        execvp(argv[0], argv);
        _exit(127);
    }
    int status;
    if (child < 0 || waitpid(child, &status, 0) < 0 || status)
        fail("this did not work: ", argv[0]);
}

static char *word(void) {
    if (!*step)
        fail("a word is missing at the end", NULL);
    return *step++;
}

static void key(char *combination) {
    char *argv[32] = {"wtype"}, *mods[4];
    int argc = 1, count = 0;
    for (char *plus; (plus = strchr(combination, '+')) && plus[1]; combination = plus + 1) {
        *plus = 0;
        if (count == 4)
            fail("too many modifiers", NULL);
        mods[count++] = combination;
        argv[argc++] = "-M";
        argv[argc++] = combination;
    }
    argv[argc++] = "-k";
    argv[argc++] = combination;
    while (count) {
        argv[argc++] = "-m";
        argv[argc++] = mods[--count];
    }
    run(argv);
}

static void shot(const char *name) {
    const char *prefix = getenv("SHOT_PREFIX"), *tool = getenv("SHOT_TOOL");
    char full[256];
    snprintf(full, sizeof full, "%s%s", prefix ? prefix : "", name);
    pause_ms(600);
    run((char *[]){(char *)tool, full, NULL});
}

int main(int argc, char **argv) {
    if (argc < 4 || !getenv("SHOT_TOOL"))
        fail("start it through tools/nested/pointer", NULL);
    width = atoi(argv[1]);
    height = atoi(argv[2]);
    step = argv + 3;
    display = wl_display_connect(NULL);
    if (!display)
        fail("no compositor", NULL);
    wl_registry_add_listener(wl_display_get_registry(display), &listener, NULL);
    wl_display_roundtrip(display);
    if (!manager)
        fail("no virtual pointer support", NULL);
    pointer = zwlr_virtual_pointer_manager_v1_create_virtual_pointer(manager, NULL);
    wl_display_roundtrip(display);
    const char *at = getenv("POINTER_AT");
    if (!at || sscanf(at, "%d, %d", &x, &y) != 2) {
        x = width / 2;
        y = height / 2;
    }

    while (*step) {
        const char *name = *step++;
        int to_x, to_y, code;
        if (!strcmp(name, "move")) {
            target(&to_x, &to_y);
            // Two events: one alone does nothing if the pointer is there already
            place(to_x ? to_x - 1 : 1, to_y);
            place(to_x, to_y);
        } else if (!strcmp(name, "glide")) {
            target(&to_x, &to_y);
            glide(to_x, to_y);
        } else if (!strcmp(name, "drag")) {
            target(&to_x, &to_y);
            press(BTN_LEFT, 1);
            glide(to_x, to_y);
            press(BTN_LEFT, 0);
        } else if (!strcmp(name, "click") || !strcmp(name, "double")) {
            code = button();
            for (int i = *name == 'd' ? 2 : 1; i; i--) {
                press(code, 1);
                press(code, 0);
            }
        } else if (!strcmp(name, "down") || !strcmp(name, "up")) {
            press(button(), *name == 'd');
        } else if (!strcmp(name, "wheel") || !strcmp(name, "hwheel")) {
            wheel(*name == 'h' ? WL_POINTER_AXIS_HORIZONTAL_SCROLL : WL_POINTER_AXIS_VERTICAL_SCROLL, number());
        } else if (!strcmp(name, "key")) {
            key(word());
        } else if (!strcmp(name, "type")) {
            run((char *[]){"wtype", "--", word(), NULL});
        } else if (!strcmp(name, "wait")) {
            pause_ms(number());
        } else if (!strcmp(name, "shot")) {
            shot(word());
        } else {
            fail("unknown step: ", name);
        }
    }
    wl_display_roundtrip(display);
    return 0;
}
