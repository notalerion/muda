#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at digiKam and gphoto2 (a whole program; one start for each question) and gnome-photos (gone); none knows a photo that was moved
"""Brings the new photos of a card, a camera or a phone into Pictures.

  photos.py WHERE      a folder a card is open in, or a device as its folder in /sys

One JSON object on each line. It is told: {thumb: N}, {bring: [N...], order: day|month|one, delete: bool}, {stop: true}.
It says:
  {found: N}, {checked: N, of: N}                                         while it looks
  {list: [{ n, name, size, film }], there, free, order, folder, deletes}  what is new, the latest first
  {thumb: N, path, turn}                                                  a small picture, path "" where there is none
  {done: N, of: N, share}                                                 while it brings
  {ended: true, brought, deleted, kept, failed, why, stopped, gone, error, folder}   kept: deleting was asked, but not all came over
  {error}                                                                 it cannot look
When the window goes while photos are brought, it goes on and tells it in a notification.
"""
import collections
import contextlib
import errno
import fcntl
import hashlib
import json
import os
import re
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import threading
import time
from datetime import datetime
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import cage  # noqa: E402
import camera  # noqa: E402
import hooks  # noqa: E402
from notice import Notice  # noqa: E402

FILMS = frozenset("mp4 mov m4v avi mts m2ts mkv 3gp mpg mpeg wmv webm insv 360".split())
PHOTOS = frozenset("jpg jpeg jpe heic heif hif avif png tif tiff gif webp dng cr2 cr3 crw nef nrw arw srf sr2 raf orf rw2 rwl pef srw x3f 3fr iiq erf mrw insp gpr"
                   .split())
CAMERA_FOLDERS = ("DCIM", "PRIVATE/M4ROOT/CLIP", "PRIVATE/AVCHD/BDMV/STREAM")
PIECE = 1 << 20
SAMPLE = 1 << 16
SPARE = 64 << 20
LARGEST_PREVIEW = 32 << 20
JPEG = b"\xff\xd8\xff"
LARGEST_WORDS = 64 << 10
THUMBS_KEPT = 300
THUMBS_WAITING = 200
REMEMBERED = 50000
UNKNOWN_SIZES = (0, 0xFFFFFFFF)
PART = ".muda-photos-part-"
STATE = hooks.state_dir()
BROUGHT = STATE / "photos-brought.jsonl"
CHOICE = hooks.Kept(STATE / "photos.json")
ORDERS = {"day": "%Y-%m-%d", "month": "%Y-%m", "one": ""}

Photo = collections.namedtuple("Photo", "folder name size when")


class Stopped(Exception):
    pass


class Unreadable(Exception):
    """The card or the camera failed, not this computer"""


def ending(name):
    return os.path.splitext(name)[1][1:].lower()


def is_ours(name):
    return not name.startswith(".") and ending(name) in FILMS | PHOTOS


def safe_name(name):
    """The name on a card is text of a stranger"""
    text = name.encode("utf-8", "replace").decode()
    clean = re.sub(r"[\x00-\x1f\x7f-\x9f/\\\u200e\u200f\u202a-\u202e\u2066-\u2069]", "_", text).lstrip(".")
    stem, end = os.path.splitext(clean)
    return stem.encode()[:200].decode(errors="ignore") + end


def sample_of(size, part):
    """What tells one photo from another without reading all of it: its size, beginning, middle and end"""
    starts = sorted({0, max(0, size // 2 - SAMPLE // 2), max(0, size - SAMPLE)})
    digest = hashlib.sha256(str(size).encode())
    for start in starts:
        piece = part(start, min(SAMPLE, size - start))
        if piece is None:
            return None
        digest.update(piece)
    return digest.hexdigest()


def at_most(room, take):
    def taken(piece):
        nonlocal room
        room -= len(piece)
        if room < 0:
            raise OSError(errno.EFBIG, "The device says more than a small picture can be")
        take(piece)
    return taken


def digest_of(file):
    digest = hashlib.sha256()
    while piece := file.read(PIECE):
        digest.update(piece)
    return digest.digest()


DELETES = False


class Card:
    """A card, a stick or any folder with the folders of a camera in it"""

    def __init__(self, root, _stopped):
        self.root = Path(root)
        self.device = self.root.stat().st_dev
        self.deletes = DELETES and not os.statvfs(self.root).f_flag & os.ST_RDONLY

    def close(self):
        pass

    def there(self):
        try:
            return self.root.stat().st_dev == self.device
        except OSError:
            return False

    def _walk(self, folder):
        with os.scandir(folder) as entries:
            for entry in entries:
                if entry.is_dir(follow_symlinks=False):
                    if not entry.name.startswith("."):
                        yield from self._walk(entry.path)
                elif entry.is_file(follow_symlinks=False) and is_ours(entry.name):
                    facts = entry.stat(follow_symlinks=False)
                    if facts.st_size:
                        yield Photo(folder, entry.name, facts.st_size, facts.st_mtime)

    def photos(self):
        for name in CAMERA_FOLDERS:
            folder = self.root / name
            if folder.is_dir() and folder.resolve() == self.root.resolve() / name:
                yield from self._walk(str(folder))

    def _open(self, photo):
        return open(os.open(os.path.join(photo.folder, photo.name), os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb", buffering=0)

    def sample(self, photo):
        with self._open(photo) as file:
            return sample_of(photo.size, lambda start, length: os.pread(file.fileno(), length, start))

    def copy(self, photo, take):
        def asked(step, *args):
            try:
                return step(*args)
            except OSError as error:
                raise Unreadable(error.strerror) from error
        with asked(self._open, photo) as file:
            while piece := asked(file.read, PIECE):
                take(piece)

    def remove(self, photo):
        path = os.path.join(photo.folder, photo.name)
        facts = os.lstat(path)
        if not stat.S_ISREG(facts.st_mode) or (facts.st_size, facts.st_mtime) != (photo.size, photo.when):
            raise Unreadable("It changed on the card")
        os.unlink(path)

    def thumb(self, photo, folder):
        """(path, how far to turn it)"""
        with self._open(photo) as file:
            turn, picture = 0, b""
            if ending(photo.name) not in FILMS:
                picture = cage.said_of(file, "exiv2", "-q", "-ep1-", "/dev/stdin", most=LARGEST_PREVIEW)
            if picture.startswith(JPEG):
                turned = cage.said_of(file, "exiv2", "-q", "-Pv", "-K", "Exif.Image.Orientation", "/dev/stdin", most=LARGEST_WORDS).strip()
                turn = {b"3": 180, b"6": 90, b"8": 270}.get(turned, 0)
            else:
                picture = cage.said_of(file, "ffmpeg", "-v", "error", "-nostdin", "-threads", "1", "-protocol_whitelist", "file,pipe", "-i", "file:/dev/stdin",
                                       "-frames:v", "1", "-vf", "scale=320:-2", "-c:v", "mjpeg", "-f", "image2pipe", "pipe:1", most=LARGEST_PREVIEW)
        if not picture.startswith(JPEG):
            return "", 0
        small = Path(folder) / "small"
        small.write_bytes(picture)
        return str(small), turn


class Device:
    """A camera or a phone"""

    def __init__(self, place, stopped):
        self.place, self.port = place, camera.port_of(place)
        self.camera = camera.Camera(self.port, stopped)
        self.deletes = DELETES

    def close(self):
        self.camera.close()

    def there(self):
        try:
            return camera.port_of(self.place) == self.port
        except (OSError, ValueError):
            return False

    def _roots(self, folder=b"/", deep=0):
        inside = self.camera.folders(folder)
        paths = {name: folder.rstrip(b"/") + b"/" + name for name in inside}
        if b"DCIM" in paths:
            return [paths[b"DCIM"]]
        if deep == 2:
            return []
        below = [root for name, path in paths.items() if name.startswith(b"store_") for root in self._roots(path, deep + 1)]
        return below or [path for name, path in paths.items() if re.match(rb"\d{3}", name)]

    def _walk(self, folder, deep=0):
        for name in self.camera.files(folder):
            if is_ours(os.fsdecode(name)):
                yield Photo(folder, name, *self.camera.info(folder, name))
        if deep < 6:
            for name in self.camera.folders(folder):
                if not name.startswith(b"."):
                    yield from self._walk(folder.rstrip(b"/") + b"/" + name, deep + 1)

    def photos(self):
        for root in self._roots():
            yield from self._walk(root)

    def sample(self, photo):
        if photo.size in UNKNOWN_SIZES:
            return None
        return sample_of(photo.size, lambda start, length: self.camera.part(photo.folder, photo.name, start, length))

    def copy(self, photo, take):
        try:
            self.camera.get(photo.folder, photo.name, take)
        except camera.CameraError as error:
            raise Unreadable(error.strerror) from error

    def remove(self, photo):
        self.camera.remove(photo.folder, photo.name)

    def _turn(self, photo):
        if ending(os.fsdecode(photo.name)) not in ("jpg", "jpeg"):
            return 0
        from PIL import Image  # noqa: PLC0415
        told, exif = bytearray(), Image.Exif()
        self.camera.get(photo.folder, photo.name, at_most(LARGEST_WORDS, told.extend), camera.EXIF)
        exif.load(bytes(told))
        return {3: 180, 6: 90, 8: 270}.get(exif.get(0x0112), 0)

    def thumb(self, photo, folder):
        small = os.path.join(folder, "small")
        with open(small, "wb") as file:
            self.camera.get(photo.folder, photo.name, at_most(LARGEST_PREVIEW, file.write), camera.PREVIEW)
        with open(small, "rb") as file:
            if file.read(len(JPEG)) != JPEG:
                return "", 0
        try:
            return small, self._turn(photo)
        except Exception:  # noqa: BLE001
            return small, 0


def pictures():
    return hooks.user_folder("PICTURES", "Pictures") or Path.home() / "Pictures"


def taken(fd, name, when):
    """The moment a photo was taken, as the photo says it, else as the camera does; None when neither knows"""
    if ending(name) in FILMS:
        said = cage.said_of(fd, "ffprobe", "-v", "error", "-protocol_whitelist", "file", "-show_entries", "format_tags=creation_time,com.apple.quicktime.creationdate",
                       "-of", "json", "file:/dev/stdin", most=LARGEST_WORDS)
        try:
            tags = json.loads(said or "{}").get("format", {}).get("tags", {})
        except ValueError:
            tags = {}
        words = [(str(tags.get("com.apple.quicktime.creationdate", ""))[:19], False), (str(tags.get("creation_time", ""))[:19] + "+00:00", True)]
    else:
        said = cage.said_of(fd, "exiv2", "-q", "-Pv", "-K", "Exif.Photo.DateTimeOriginal", "-K", "Exif.Photo.DateTimeDigitized", "/dev/stdin", most=LARGEST_WORDS).decode(errors="replace")
        words = [(line.strip()[:19].replace(":", "-", 2), False) for line in said.splitlines()]
    for text, universal in words:
        with contextlib.suppress(ValueError, OverflowError, OSError):
            moment = datetime.fromisoformat(text)
            if 1980 <= moment.year <= datetime.now().year + 1:
                return moment.astimezone() if universal else moment
    with contextlib.suppress(ValueError, OverflowError, OSError):
        moment = datetime.fromtimestamp(when)
        if moment.year >= 1980:
            return moment
    return None


class Shelf:
    """Pictures: which photos lie there already, and how a new one comes in"""

    def __init__(self, root):
        self.root = root
        self.remembered = self._read()
        self.by_size = {}

    def _read(self):
        found = []
        with contextlib.suppress(OSError), open(BROUGHT, encoding="utf-8") as lines:
            for line in lines:
                with contextlib.suppress(ValueError, KeyError, TypeError):
                    each = json.loads(line)
                    found.append((int(each["size"]), str(each["sample"]), str(each["name"]), str(each["to"])))
        if len(found) > 2 * REMEMBERED:
            found = found[-REMEMBERED:]
            hooks.write(BROUGHT, "".join(self._line(each) for each in found))
        return found

    @staticmethod
    def _line(each):
        return json.dumps(dict(zip(("size", "sample", "name", "to"), each, strict=True))) + "\n"

    def remember(self, size, sample, name, path):
        each = (size, sample, name, str(path.relative_to(self.root)))
        BROUGHT.parent.mkdir(parents=True, exist_ok=True)
        with open(BROUGHT, "a", encoding="utf-8") as file:
            file.write(self._line(each))

    def look(self, sizes):
        """What lies here in one of these sizes, wherever it was moved, and what was brought and changed since"""
        self.by_size = {size: {"files": [], "samples": set(), "names": set()} for size in sizes}
        for folder, _, names in os.walk(self.root):
            for name in names:
                if name.startswith(PART):
                    continue
                path = os.path.join(folder, name)
                with contextlib.suppress(OSError):
                    facts = os.lstat(path)
                    if stat.S_ISREG(facts.st_mode) and facts.st_size in self.by_size:
                        self.by_size[facts.st_size]["files"].append(path)
        for size, sample, name, to in self.remembered:
            if size in self.by_size and (self.root / to).is_file():
                self.by_size[size]["samples"].add(sample)
                self.by_size[size]["names"].add(name)

    def has(self, photo, sample):
        """sample() is only asked when something here has the size of the photo"""
        here = self.by_size.get(photo.size)
        if not here or not (here["files"] or here["samples"]):
            return False
        wanted, name = sample(), safe_name(os.fsdecode(photo.name))
        while here["files"]:
            path = here["files"].pop()
            here["names"].add(os.path.basename(path))
            with contextlib.suppress(OSError), open(path, "rb") as file:
                here["samples"].add(sample_of(photo.size, lambda start, length: os.pread(file.fileno(), length, start)))
        return wanted in here["samples"] if wanted else name in here["names"]

    @contextlib.contextmanager
    def part(self):
        """An open file without a name: a stop, a crash or a power cut leaves nothing. Where the disk cannot do that it has a hidden name,
        and the next time takes away what a crash left"""
        self.root.mkdir(parents=True, exist_ok=True)
        path = None
        try:
            fd = os.open(self.root, os.O_TMPFILE | os.O_RDWR | os.O_CLOEXEC, 0o666)
        except OSError as error:
            if error.errno not in (errno.EOPNOTSUPP, errno.EISDIR, errno.EINVAL, errno.ENOENT):
                raise
            fd, path = tempfile.mkstemp(prefix=PART, dir=self.root)
        try:
            yield fd, path
        finally:
            os.close(fd)
            if path:
                Path(path).unlink(missing_ok=True)

    def sweep(self):
        for left in self.root.glob(f"{PART}*"):
            left.unlink(missing_ok=True)

    def place(self, fd, path, folder, name):
        """The first free name; never over something that is there"""
        folder.mkdir(parents=True, exist_ok=True)

        def link(free):
            if path:
                hooks.move(path, free)
                return
            at = os.open(folder, os.O_DIRECTORY | os.O_PATH)
            try:
                os.link(f"/proc/self/fd/{fd}", free.name, dst_dir_fd=at, follow_symlinks=True)
            finally:
                os.close(at)
        return hooks.first_free(folder / name, link)


def settle(folder):
    fd = os.open(folder, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def read_back(path):
    """From the disk, not from memory"""
    with open(path, "rb", buffering=0) as file:
        os.posix_fadvise(file.fileno(), 0, 0, os.POSIX_FADV_DONTNEED)
        return digest_of(file)


class Work:
    def __init__(self, where):
        self.where, self.source, self.photos = where, None, []
        self.shelf = Shelf(pictures())
        self.stopped, self.leaving, self.bringing = False, False, False
        self.order, self.thumbs = None, collections.deque(maxlen=THUMBS_WAITING)
        self.wake = threading.Condition()
        self.notice, self.told = None, 0.0
        self.answer, self.answered = "", threading.Event()
        self.small = tempfile.mkdtemp(prefix="muda-photos-", dir=os.environ.get("XDG_RUNTIME_DIR"))
        self.smalls = collections.deque()

    def say(self, **what):
        with contextlib.suppress(BrokenPipeError, ValueError):
            print(json.dumps(what), flush=True)

    def hear(self, asked):
        with self.wake:
            if "thumb" in asked:
                self.thumbs.append(int(asked["thumb"]))
            elif "bring" in asked and not self.bringing:
                self.stopped, self.bringing, self.order = False, True, asked
            elif "stop" in asked:
                self.stopped = True
            self.wake.notify()

    def leave(self):
        """The window is gone: work that runs goes on with a notification, anything else ends"""
        with self.wake:
            self.leaving = True
            if self.bringing:
                self.notice = Notice("Photos", "Bringing photos over", "camera-photo")
                self.notice.listen(self.pressed)
            else:
                self.stopped = True
            self.wake.notify()

    def pressed(self, what):
        if what == "stop":
            self.hear({"stop": True})
        elif not self.bringing:
            self.answer = what
            self.answered.set()

    def run(self):
        try:
            if self.look():
                self.serve()
        finally:
            if self.source:
                self.source.close()
            shutil.rmtree(self.small, ignore_errors=True)

    def serve(self):
        while True:
            with self.wake:
                self.wake.wait_for(lambda: self.order or self.thumbs or self.leaving)
                order, self.order = self.order, None
                if not order and self.leaving:
                    return
                n = None if order else self.thumbs.pop()
            if order:
                self.forget_previews()
                self.bring(order)
            elif 0 <= n < len(self.photos):
                self.thumb(n)

    def look(self):
        if not self.where or not os.path.exists(self.where):
            self.say(error="No device was found. Put it in, unlock it if it is a phone, then try again.")
            return False
        try:
            self.source = (Device if camera.is_place(self.where) else Card)(self.where, lambda: self.stopped)
            for photo in self.source.photos():
                if self.stopped:
                    return False
                self.photos.append(photo)
                if len(self.photos) % 50 == 0:
                    self.say(found=len(self.photos))
            self.photos.sort(key=lambda photo: photo.when, reverse=True)
            fresh = self.fresh()
        except (OSError, ValueError) as error:
            code = getattr(error, "code", None)
            self.say(error="Another program uses this device. Close it, then try again." if code == camera.CLAIMED else
                     getattr(error, "strerror", None) or "This device cannot be read")
            return False
        if self.stopped:
            return False
        at = next(folder for folder in (self.shelf.root, *self.shelf.root.parents) if folder.exists())
        name = lambda photo: safe_name(os.fsdecode(photo.name))
        self.say(list=[{"n": n, "name": name(self.photos[n]), "size": self.photos[n].size, "film": ending(name(self.photos[n])) in FILMS} for n in fresh],
                 there=len(self.photos) - len(fresh), free=shutil.disk_usage(at).free, order=self.kept_order(), folder=str(self.shelf.root), deletes=self.source.deletes)
        return True

    @staticmethod
    def kept_order():
        order = CHOICE.read().get("order")
        return order if order in ORDERS else "month"

    def fresh(self):
        self.shelf.look({photo.size for photo in self.photos})
        fresh = []
        for n, photo in enumerate(self.photos):
            if self.stopped:
                break
            if not self.is_here(photo):
                fresh.append(n)
            if n % 50 == 49:
                self.say(checked=n + 1, of=len(self.photos))
        return fresh

    def is_here(self, photo):
        try:
            return self.shelf.has(photo, lambda: self.source.sample(photo))
        except OSError:
            if not self.source.there():
                raise
            return False

    def thumb(self, n):
        folder = tempfile.mkdtemp(dir=self.small)
        try:
            path, turn = self.source.thumb(self.photos[n], folder)
        except OSError:
            path, turn = "", 0
        self.smalls.append(folder)
        if len(self.smalls) > THUMBS_KEPT:
            shutil.rmtree(self.smalls.popleft(), ignore_errors=True)
        self.say(thumb=n, path=path, turn=turn)

    def forget_previews(self):
        """The window does not show them again once photos are brought over"""
        self.thumbs.clear()
        while self.smalls:
            shutil.rmtree(self.smalls.popleft(), ignore_errors=True)

    def progress(self, done, of, share):
        now = time.monotonic()
        if now - self.told < 0.2:
            return
        self.told = now
        self.say(done=done, of=of, share=share)
        if self.notice:
            self.notice.progress(share, f"{done} of {of}")

    def bring(self, order):
        """Each photo is whole in its place before the next one begins; the device loses nothing before all of them are"""
        wanted = [self.photos[n] for n in order["bring"] if isinstance(n, int) and 0 <= n < len(self.photos)]
        folders, delete = order.get("order") if order.get("order") in ORDERS else "month", DELETES and order.get("delete") is True
        result = {"brought": 0, "deleted": 0, "kept": False, "failed": 0, "why": "", "stopped": False, "gone": False, "error": "", "folder": str(self.shelf.root)}
        total, before, places, copies = (2 if delete else 1) * sum(photo.size for photo in wanted) or 1, 0, set(), []
        STATE.mkdir(parents=True, exist_ok=True)
        with open(STATE / "photos.lock", "a", encoding="utf-8") as lock:
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                CHOICE.write({"order": folders})
                self.shelf.root.mkdir(parents=True, exist_ok=True)
                self.shelf.sweep()
                for done, photo in enumerate(wanted):
                    at = lambda come, done=done, before=before: self.progress(done, len(wanted), min(1.0, (before + come) / total))
                    try:
                        path, digest = self.one(photo, folders, at)
                        copies.append((photo, path, digest))
                        result["brought"] += 1
                        places.add(path.parent)
                    except Unreadable as error:
                        if self.stopped:
                            raise Stopped from None
                        if not self.source.there():
                            result["gone"] = True
                            break
                        result["failed"] += 1
                        result["why"] = result["why"] or f"{safe_name(os.fsdecode(photo.name))}: {error}"
                    before += photo.size
                if delete and len(copies) == len(wanted):
                    self.clear(copies, lambda checked: self.progress(len(wanted), len(wanted), min(1.0, (before + checked) / total)), result)
            except Stopped:
                result["stopped"] = True
            except BlockingIOError:
                result["error"] = "Photos are being brought over already. Wait until that is done."
            except OSError as error:
                result["error"] = error.strerror or str(error)
        result["kept"] = delete and bool(copies) and not result["deleted"]
        if len(places) == 1:
            result["folder"] = str(places.pop())
        self.end(result)

    def one(self, photo, folders, at):
        name = safe_name(os.fsdecode(photo.name))
        if self.stopped:
            raise Stopped
        if shutil.disk_usage(self.shelf.root).free < (0 if photo.size in UNKNOWN_SIZES else photo.size) + SPARE:
            raise OSError(errno.ENOSPC, "There is no more room on the disk of this computer")
        with self.shelf.part() as (fd, part):
            digest, come = hashlib.sha256(), 0

            def take(piece):
                nonlocal come
                if self.stopped:
                    raise Stopped
                view = memoryview(piece)
                while view:
                    view = view[os.write(fd, view):]
                digest.update(piece)
                come += len(piece)
                at(come)
            self.source.copy(photo, take)
            if not come or (photo.size not in UNKNOWN_SIZES and come != photo.size):
                raise Unreadable("Only a part of it could be read")
            moment = taken(fd, name, photo.when)
            if photo.when > 0:
                os.utime(fd, (photo.when, photo.when))
            os.fsync(fd)
            folder = self.shelf.root / (moment.strftime(ORDERS[folders]) if moment else "")
            path = self.shelf.place(fd, part, folder, name)
            os.fsync(fd)
            sample = sample_of(come, lambda start, length: os.pread(fd, length, start))
        self.shelf.remember(photo.size, sample, name, path)
        return path, digest.digest()

    def clear(self, copies, at, result):
        for folder in {folder for _, path, _ in copies for folder in (path.parent, self.shelf.root)}:
            settle(folder)
        checked = 0
        for photo, path, wanted in copies:
            if self.stopped:
                raise Stopped
            if read_back(path) != wanted:
                result["why"] = f"{path.name}: it is not the same on the disk"
                return
            checked += photo.size
            at(checked)
        for photo, path, _ in copies:
            if self.stopped:
                raise Stopped
            if photo.size in UNKNOWN_SIZES:
                result["why"] = result["why"] or f"{path.name}: the device does not say how large it is, so nobody can tell that it came over whole. It stays there"
                continue
            try:
                self.source.remove(photo)
                result["deleted"] += 1
            except (OSError, Unreadable) as error:
                if not self.source.there():
                    result["gone"] = True
                    return
                result["why"] = result["why"] or f"{path.name}: it could not be deleted from the device ({getattr(error, 'strerror', None) or error})"

    def end(self, result):
        with self.wake:
            self.bringing = False
            notice = self.notice
        self.say(ended=True, **result)
        if notice:
            self.tell(notice, result)

    def tell(self, notice, result):
        count = result["brought"]
        parts = ["1 photo is in Pictures" if count == 1 else f"{count} photos are in Pictures"]
        if result["deleted"]:
            parts.append(f"{result['deleted']} deleted from the device")
        if result["kept"]:
            parts.append("Nothing was deleted from the device")
        if result["failed"]:
            parts.append(f"{result['failed']} could not be read")
        if result["gone"]:
            parts.append("The device was taken out. The rest comes the next time")
        parts += [words for words in (result["error"], result["why"]) if words]
        title = "Stopped" if result["stopped"] else "Not all photos came over" if len(parts) > 1 + bool(result["deleted"]) else "The photos are here"
        text = ". ".join(parts) + "."
        notice.send(title, text, [("default", "Open")] if count else [], 10000)
        if count and not self.answered.wait(60):
            notice.send(title, text, timeout=10000)
        notice.monitor.terminate()
        if self.answer == "default":
            subprocess.Popen([str(Path(__file__).resolve().parent.parent / "files" / "open"), result["folder"]], start_new_session=True)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    os.nice(5)
    work = Work(sys.argv[1])
    signal.signal(signal.SIGTERM, lambda *_: work.hear({"stop": True}))
    worker = threading.Thread(target=work.run)
    worker.start()
    for line in sys.stdin:
        with contextlib.suppress(ValueError, TypeError, AttributeError):
            work.hear(json.loads(line))
    work.leave()
    worker.join()


if __name__ == "__main__":
    main()
