# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at wp_security_context_v1 (it takes the layer shell away too) and the wire format,
# https://wayland.freedesktop.org/docs/html/ch04.html#sect-Protocol-Wire-Format
"""A Wayland socket that offers only what a window that shows something needs: no keys typed, no picture of the screen,
no clipboard, no keyboard, no window but a layer. Everything else passes unchanged."""

import contextlib
import os
import socket
import struct
import threading

OFFERED = frozenset((
    "wl_compositor", "wl_subcompositor", "wl_shm", "wl_output", "wl_seat", "wl_drm", "xdg_wm_base", "zwlr_layer_shell_v1", "zxdg_output_manager_v1",
    "zwp_linux_dmabuf_v1", "wp_linux_drm_syncobj_manager_v1", "wp_viewporter", "wp_fractional_scale_manager_v1", "wp_cursor_shape_manager_v1",
    "wp_presentation", "wp_single_pixel_buffer_manager_v1", "zwp_pointer_gestures_v1",
))
DISPLAY, GET_REGISTRY, BIND, GLOBAL = 1, 1, 0, 0
WINDOW_SHELL, GET_WINDOW_SURFACE = "xdg_wm_base", 2
LAYER_SHELL, GET_LAYER_SURFACE, SET_KEYBOARD_INTERACTIVITY, DESTROY_SURFACE = "zwlr_layer_shell_v1", 0, 4, 7
HEADER = 8
LIBWAYLAND_FDS_AT_ONCE = 28
MOST_FDS_WAITING = 256
MOST_CLIENTS = 8


class Broken(Exception):
    pass


def messages(buffer):
    """The whole messages at the start of the buffer, taken out of it: (object, opcode, bytes)."""
    found, at = [], 0
    while len(buffer) - at >= HEADER:
        target, word = struct.unpack_from("=II", buffer, at)
        size = word >> 16
        if size < HEADER or size % 4:
            raise Broken
        if len(buffer) - at < size:
            break
        found.append((target, word & 0xFFFF, bytes(buffer[at:at + size])))
        at += size
    del buffer[:at]
    return found


def number(message, at=HEADER):
    return struct.unpack_from("=I", message, at)[0]


def bound(message):
    """The id a bind gives: after the name, the interface as a string filled up to four bytes, and the version."""
    at = HEADER + 8 + (number(message, HEADER + 4) + 3 & ~3) + 4
    if len(message) != at + 4:
        raise Broken
    return number(message, at)


class Client:
    def __init__(self, inside, outside):
        self.inside, self.outside = inside, outside
        self.registries, self.names = set(), {}
        self.shells, self.layers, self.window_shells = set(), set(), set()

    def asked(self, target, opcode, message):
        """Whether a request of the window goes on to the compositor. One that must not be ends the client."""
        if target == DISPLAY and opcode == GET_REGISTRY:
            self.registries.add(number(message))
        elif target in self.registries:
            if opcode != BIND or number(message) not in self.names:
                raise Broken
            new = bound(message)
            if self.names[number(message)] == LAYER_SHELL:
                self.shells.add(new)
            elif self.names[number(message)] == WINDOW_SHELL:
                self.window_shells.add(new)
        elif target in self.window_shells and opcode == GET_WINDOW_SURFACE:
            raise Broken
        elif target in self.shells and opcode == GET_LAYER_SURFACE:
            self.layers.add(number(message))
        elif target in self.layers and opcode == SET_KEYBOARD_INTERACTIVITY and number(message) != 0:
            raise Broken
        elif target in self.layers and opcode == DESTROY_SURFACE:
            self.layers.discard(target)
        return True

    def told(self, target, opcode, message):
        """Whether an event of the compositor goes on to the window."""
        if target not in self.registries or opcode != GLOBAL:
            return True
        name, length = struct.unpack_from("=II", message, HEADER)
        interface = message[HEADER + 8:HEADER + 8 + length - 1].decode("ascii", "replace")
        if interface not in OFFERED:
            return False
        self.names[name] = interface
        return True

    def carry(self, source, target, passes):
        buffer, held = bytearray(), []
        try:
            while True:
                data, fds, _, _ = socket.recv_fds(source, 65536, 253, socket.MSG_CMSG_CLOEXEC)
                held += fds
                if not data or len(held) > MOST_FDS_WAITING:
                    return
                buffer += data
                out = b"".join(message for to, opcode, message in messages(buffer) if passes(to, opcode, message))
                while held and out:
                    now, held = held[:LIBWAYLAND_FDS_AT_ONCE], held[LIBWAYLAND_FDS_AT_ONCE:]
                    try:
                        sent = socket.send_fds(target, [out if not held else out[:4]], now)
                    finally:
                        for fd in now:
                            os.close(fd)
                    out = out[sent:]
                target.sendall(out)
        except (OSError, Broken, struct.error):
            return
        finally:
            for fd in held:
                os.close(fd)
            for end in (self.inside, self.outside):
                with contextlib.suppress(OSError):
                    end.shutdown(socket.SHUT_RDWR)

    def run(self):
        with self.inside, self.outside:
            back = threading.Thread(target=self.carry, args=(self.outside, self.inside, self.told), daemon=True)
            back.start()
            self.carry(self.inside, self.outside, self.asked)
            back.join()


class Door:
    """Opens at `path` and leads to the compositor at `compositor`, until it is closed."""

    def __init__(self, path, compositor):
        self.path, self.compositor = path, str(compositor)
        path.unlink(missing_ok=True)
        self.places = threading.BoundedSemaphore(MOST_CLIENTS)
        self.listener = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.listener.bind(str(path))
        path.chmod(0o600)
        self.listener.listen()
        threading.Thread(target=self.wait, daemon=True).start()

    def wait(self):
        while True:
            try:
                inside, _ = self.listener.accept()
            except OSError:
                return
            if self.places.acquire(blocking=False):
                threading.Thread(target=self.serve, args=(inside,), daemon=True).start()
            else:
                inside.close()

    def serve(self, inside):
        try:
            outside = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            try:
                outside.connect(self.compositor)
            except OSError:
                outside.close()
                inside.close()
                return
            Client(inside, outside).run()
        finally:
            self.places.release()

    def close(self):
        self.listener.close()
        self.path.unlink(missing_ok=True)
