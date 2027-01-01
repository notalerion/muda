# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at gphoto2 (one start for each question), python-gphoto2 (not in the packages of Arch) and libmtp (no cameras, no iPhone)
"""A camera or phone over PTP or MTP, through libgphoto2, which kamera brings along. The interface: http://www.gphoto.org/doc/api/"""
import ctypes as c
import os
import subprocess
import time
from pathlib import Path

PREVIEW, NORMAL, EXIF = 0, 1, 4
OK, FAILED, NOT_SUPPORTED, CLAIMED = 0, -1, -6, -53
SIZE_KNOWN, TIME_KNOWN = 1 << 2, 1 << 7


class Abilities(c.Structure):
    _fields_ = [("model", c.c_char * 128), ("status", c.c_int), ("port", c.c_int), ("speed", c.c_int * 64), ("operations", c.c_int),
                ("file_operations", c.c_int), ("folder_operations", c.c_int), ("usb", c.c_int * 5), ("library", c.c_char * 1024),
                ("id", c.c_char * 1024), ("device_type", c.c_int), ("reserved", c.c_int * 7)]


class PreviewInfo(c.Structure):
    _fields_ = [("fields", c.c_int), ("status", c.c_int), ("size", c.c_uint64), ("type", c.c_char * 64), ("width", c.c_uint32), ("height", c.c_uint32)]


class FileInfo(c.Structure):
    _fields_ = [*PreviewInfo._fields_, ("permissions", c.c_int), ("mtime", c.c_long)]


class AudioInfo(c.Structure):
    _fields_ = PreviewInfo._fields_[:4]


class Info(c.Structure):
    _fields_ = [("preview", PreviewInfo), ("file", FileInfo), ("audio", AudioInfo)]


Told = c.CFUNCTYPE(c.c_int, c.c_void_p, c.POINTER(c.c_uint64))
Moved = c.CFUNCTYPE(c.c_int, c.c_void_p, c.POINTER(c.c_ubyte), c.POINTER(c.c_uint64))
Cancel = c.CFUNCTYPE(c.c_int, c.c_void_p, c.c_void_p)


class Handler(c.Structure):
    _fields_ = [("size", Told), ("read", Moved), ("write", Moved)]


class CameraError(OSError):
    def __init__(self, code, text):
        super().__init__(code, text)
        self.code = code


class Camera:
    def __init__(self, port, stopped):
        try:
            self.lib, self.ports = c.CDLL("libgphoto2.so.6"), c.CDLL("libgphoto2_port.so.12")
        except OSError:
            raise CameraError(FAILED, "Photos of a camera or phone need the package kamera. Install it, then try again.") from None
        self.ports.gp_port_result_as_string.restype = self.lib.gp_result_as_string.restype = c.c_char_p
        self.lib.gp_context_new.restype = c.c_void_p
        self.context = c.c_void_p(self.lib.gp_context_new())
        self.cancel = Cancel(lambda *_: int(stopped()))
        self.lib.gp_context_set_cancel_func.restype = None
        self.lib.gp_context_set_cancel_func(self.context, self.cancel, None)
        self.camera = None
        self._open(port)

    def _do(self, function, *args):
        code = function(*args)
        if code < OK:
            raise CameraError(code, self.lib.gp_result_as_string(code).decode(errors="replace"))
        return code

    def _made(self, function, *args):
        made = c.c_void_p()
        self._do(function, c.byref(made), *args)
        return made

    def _model_at(self, port, ports):
        models, found = self._made(self.lib.gp_abilities_list_new), self._made(self.lib.gp_list_new)
        try:
            self._do(self.lib.gp_abilities_list_load, models, self.context)
            self._do(self.lib.gp_abilities_list_detect, models, ports, found, self.context)
            name, at = c.c_char_p(), c.c_char_p()
            for n in range(self._do(self.lib.gp_list_count, found)):
                self.lib.gp_list_get_value(found, n, c.byref(at))
                if at.value == port:
                    self.lib.gp_list_get_name(found, n, c.byref(name))
                    abilities = Abilities()
                    self._do(self.lib.gp_abilities_list_get_abilities, models, self._do(self.lib.gp_abilities_list_lookup_model, models, name), c.byref(abilities))
                    return abilities
            raise CameraError(FAILED, "This device does not show its photos")
        finally:
            self.lib.gp_list_free(found)
            self.lib.gp_abilities_list_free(models)

    def _open(self, port):
        ports = self._made(self.ports.gp_port_info_list_new)
        try:
            self._do(self.ports.gp_port_info_list_load, ports)
            abilities, info = self._model_at(port.encode(), ports), c.c_void_p()
            self._do(self.ports.gp_port_info_list_get_info, ports, self._do(self.ports.gp_port_info_list_lookup_path, ports, port.encode()), c.byref(info))
            camera = self._made(self.lib.gp_camera_new)
            self.lib.gp_camera_set_abilities.argtypes = [c.c_void_p, Abilities]
            try:
                self._do(self.lib.gp_camera_set_abilities, camera, abilities)
                self._do(self.lib.gp_camera_set_port_info, camera, info)
                self._start(camera)
            except CameraError:
                self.lib.gp_camera_free(camera)
                raise
            self.camera = camera
        finally:
            self.ports.gp_port_info_list_free(ports)

    def _start(self, camera):
        try:
            self._do(self.lib.gp_camera_init, camera, self.context)
        except CameraError as error:
            if error.code != CLAIMED:
                raise
            # Files keeps a phone for itself until it is unplugged; its helper starts anew when it is needed:
            # https://invent.kde.org/network/kio-extras/-/blob/master/mtp/kiod_module/mtpdevice.cpp
            subprocess.run(["busctl", "--user", "--auto-start=no", "call", "org.kde.kiod6", "/MainApplication", "org.qtproject.Qt.QCoreApplication", "quit"],
                           capture_output=True, check=False, timeout=10)
            for left in range(5, -1, -1):
                time.sleep(0.5)  # why: that a USB device is free again has no event
                try:
                    self._do(self.lib.gp_camera_init, camera, self.context)
                    return
                except CameraError as again:
                    if again.code != CLAIMED or not left:
                        raise

    def close(self):
        if self.camera:
            self.lib.gp_camera_exit(self.camera, self.context)
            self.lib.gp_camera_free(self.camera)
            self.camera = None

    def _names(self, function, folder):
        found = self._made(self.lib.gp_list_new)
        try:
            self._do(function, self.camera, folder, found, self.context)
            name, names = c.c_char_p(), []
            for n in range(self._do(self.lib.gp_list_count, found)):
                self.lib.gp_list_get_name(found, n, c.byref(name))
                names.append(name.value)
            return names
        finally:
            self.lib.gp_list_free(found)

    def folders(self, folder):
        return self._names(self.lib.gp_camera_folder_list_folders, folder)

    def files(self, folder):
        return self._names(self.lib.gp_camera_folder_list_files, folder)

    def info(self, folder, name):
        """(size, time), 0 for what the camera does not say"""
        info = Info()
        self._do(self.lib.gp_camera_file_get_info, self.camera, folder, name, c.byref(info), self.context)
        known = info.file.fields
        return info.file.size if known & SIZE_KNOWN else 0, info.file.mtime if known & TIME_KNOWN else 0

    def part(self, folder, name, start, length):
        """Bytes from the middle of a file; None where the camera only gives whole ones"""
        room, size = c.create_string_buffer(length), c.c_uint64(length)
        code = self.lib.gp_camera_file_read(self.camera, folder, name, NORMAL, c.c_uint64(start), room, c.byref(size), self.context)
        if code == NOT_SUPPORTED:
            return None
        self._do(lambda: code)
        return room.raw[:size.value]

    def get(self, folder, name, take, kind=NORMAL):
        """take(bytes) for each piece as it comes; what take raises ends it and is raised here"""
        fell = []

        def write(_, data, length):
            try:
                take(c.string_at(data, length[0]))
                return OK
            except Exception as error:
                fell.append(error)
                return FAILED
        handler = Handler(Told(lambda *_: NOT_SUPPORTED), Moved(lambda *_: NOT_SUPPORTED), Moved(write))
        file = self._made(self.lib.gp_file_new_from_handler, c.byref(handler), None)
        try:
            self._do(self.lib.gp_camera_file_get, self.camera, folder, name, kind, file, self.context)
        except CameraError:
            if fell:
                raise fell[0] from None
            raise
        finally:
            self.lib.gp_file_free(file)
        if fell:
            raise fell[0]

    def remove(self, folder, name):
        self._do(self.lib.gp_camera_file_delete, self.camera, folder, name, self.context)


def port_of(place):
    """The USB port, as libgphoto2 names it, of a device in /sys"""
    number = lambda name: int((Path(place) / name).read_text(encoding="ascii"))
    return f"usb:{number('busnum'):03d},{number('devnum'):03d}"


def is_place(place):
    return os.path.realpath(place).startswith("/sys/devices/") and os.path.exists(f"{place}/busnum")
