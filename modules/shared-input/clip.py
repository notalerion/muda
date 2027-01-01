# SPDX-License-Identifier: GPL-3.0-or-later
# From: modules/shared-input/companion.py, its part of this subject
"""What may leave and enter by the clipboard: kinds, sizes, files, the lock."""

import errno
import hashlib
import json
import os
import secrets
import stat
import struct
import urllib.parse

import config
import wire

SENSITIVE_TYPES = ("x-kde-passwordmanagerhint", "x-kde-passwordmanager", "sensitive")
ALLOWED_IMAGE_MIMES = ("image/png", "image/jpeg", "image/bmp", "image/gif", "image/webp")
ALLOWED_RAW_TEXT_MIMES = ("UTF8_STRING", "STRING", "TEXT")
FILE_MIME = "application/x-muda-file-v1"
DEFAULT_FILE_MAX_BYTES = 25 * 1024 * 1024
MAX_FILES_PER_COPY = 20
SAME_COPY_SECONDS = 3.0


def _loginctl_session_props(sid):
    rc, out = config.run_cmd(
        ["loginctl", "show-session", sid, "-p", "State", "-p", "Class", "-p", "LockedHint"],
        2,
    )
    if rc != 0 or not out:
        return None
    props = {}
    for line in out.splitlines():
        if "=" in line:
            k, _, v = line.partition("=")
            props[k.strip().lower()] = v.strip().lower()
    return props


def is_session_locked(runtime_dir=None):
    """Fail-closed session lock check: blocks clipboard and file sync while locked or indeterminate."""
    override = os.environ.get("MUDA_SHARED_INPUT_LOCK_FILE")
    if override:
        try:
            with open(override, "r", encoding="utf-8") as f:
                return f.read().strip() != "0"
        except OSError:
            return True

    rt = runtime_dir or config.runtime_dir()
    lock_file = os.path.join(rt, "muda-session-locked")
    try:
        with open(lock_file, "r", encoding="utf-8") as f:
            if f.read().strip() == "1":
                return True
    except OSError:
        pass

    if not config.have("loginctl"):
        return True

    sid = (os.environ.get("XDG_SESSION_ID") or "").strip()
    if sid:
        props = _loginctl_session_props(sid)
        if props is not None:
            hint = props.get("lockedhint")
            if hint == "yes":
                return True
            if hint == "no":
                return False

    uid_str = str(os.getuid())
    rc, out = config.run_cmd(["loginctl", "list-sessions", "--no-legend", "--no-pager"], 2)
    saw_unlocked = False
    if rc == 0 and out:
        for line in out.splitlines():
            parts = line.split()
            if len(parts) < 2 or parts[1] != uid_str:
                continue
            props = _loginctl_session_props(parts[0])
            if props is None:
                continue
            sclass = props.get("class", "")
            sstate = props.get("state", "")
            if sclass not in ("", "user") or sstate not in ("active", "online"):
                continue
            hint = props.get("lockedhint")
            if hint == "yes":
                return True
            if hint == "no":
                saw_unlocked = True
    if saw_unlocked:
        return False

    rc_u, disp = config.run_cmd(["loginctl", "show-user", uid_str, "-p", "Display", "--value"], 2)
    if rc_u == 0 and disp.strip():
        props = _loginctl_session_props(disp.strip())
        if props is not None and props.get("lockedhint") == "no":
            return False

    # Cannot determine lock state from logind -> fail closed (treat as locked).
    return True


def classify(types, allow_files=False):
    """Select MIME type from `wl-paste --list-types`; returns 'skip' for password-manager entries."""
    low = [t.strip().lower() for t in types if t.strip()]
    if any(t.split(";")[0] in SENSITIVE_TYPES or "passwordmanager" in t for t in low):
        return "skip"
    if allow_files and "text/uri-list" in low:
        return ("files", "text/uri-list")
    for t in low:
        if t.startswith("text/plain"):
            return ("text", [x for x in types if x.strip().lower() == t][0].strip())
    for pref in ("text", "string", "utf8_string"):
        for t in types:
            if t.strip().lower() == pref:
                return ("text", t.strip())
    for t in low:
        if t in ALLOWED_IMAGE_MIMES:
            return ("image", t)
    return None


def _truncate_utf8(text, max_bytes):
    if max_bytes <= 0:
        return ""
    raw = text.encode("utf-8")
    if len(raw) <= max_bytes:
        return text
    return raw[:max_bytes].decode("utf-8", "ignore")


def sanitize_filename(raw_name, max_bytes=200):
    """Strip traversal, control chars, leading dots, and cap UTF-8 bytes safely under NAME_MAX."""
    base = str(raw_name or "").replace("\\", "/").rsplit("/", 1)[-1]
    clean = "".join(ch for ch in base if ord(ch) >= 32 and ord(ch) != 127 and ch not in ("/", "\\", "\0"))
    clean = clean.lstrip(". ").strip()
    if not clean or clean in (".", ".."):
        return "received-file"
    if len(clean.encode("utf-8")) > max_bytes or len(clean) > 120:
        stem, ext = os.path.splitext(clean)
        ext = _truncate_utf8(ext[:20], 32)
        stem_budget = max(1, max_bytes - len(ext.encode("utf-8")))
        stem = _truncate_utf8(stem[: max(1, 120 - len(ext))], stem_budget).rstrip(" .")
        clean = (stem or "received-file") + ext
    return clean


def default_receive_dir(cfg):
    raw = str((cfg or {}).get("file_receive_dir") or "").strip()
    if raw:
        return os.path.expanduser(raw)
    dl = (os.environ.get("XDG_DOWNLOAD_DIR") or "").strip()
    base = dl if dl else os.path.join(os.path.expanduser("~"), "Downloads")
    return os.path.join(base, "SharedDesk")


def _ensure_safe_dir(path):
    """Create receive dir (mode 0700) and refuse symlinked target or parent symlink escape."""
    abs_path = os.path.abspath(path)
    if os.path.islink(abs_path):
        raise OSError("refusing symlinked receive directory")
    if not os.path.exists(abs_path):
        os.makedirs(abs_path, mode=0o700, exist_ok=True)
    st = os.lstat(abs_path)
    if not stat.S_ISDIR(st.st_mode) or stat.S_ISLNK(st.st_mode):
        raise OSError("receive path is not a real directory")
    return os.path.realpath(abs_path)


def save_received_file(receive_dir, raw_name, data, expected_sha256, max_bytes=DEFAULT_FILE_MAX_BYTES):
    """Write a received file atomically into one folder with mode 0600, never overwriting or following links."""
    if not isinstance(data, (bytes, bytearray)) or len(data) == 0 or len(data) > max_bytes:
        raise ValueError("file size out of bounds")
    if hashlib.sha256(data).hexdigest() != str(expected_sha256 or "").lower():
        raise ValueError("file sha256 mismatch")

    safe_dir = _ensure_safe_dir(receive_dir)
    safe_name = sanitize_filename(raw_name)
    stem, ext = os.path.splitext(safe_name)

    tmp_name = ".muda-recv-%d-%s.tmp" % (os.getpid(), secrets.token_hex(8))
    tmp_path = os.path.join(safe_dir, tmp_name)
    fd = os.open(tmp_path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0), 0o600)
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp_path, 0o600)

        for idx in range(10000):
            cand = safe_name if idx == 0 else ("%s (%d)%s" % (stem, idx, ext))
            dest = os.path.join(safe_dir, cand)
            if os.path.dirname(os.path.abspath(dest)) != safe_dir:
                raise ValueError("destination escaped receive directory")
            try:
                os.link(tmp_path, dest)
                return dest
            except FileExistsError:
                continue
            except OSError as exc:
                if exc.errno not in (errno.EPERM, errno.EOPNOTSUPP, errno.EXDEV, errno.ENOSYS, errno.EMLINK):
                    raise
                # Fallback for filesystems without hard links (e.g. FAT/exFAT/FUSE): still O_EXCL + O_NOFOLLOW.
                try:
                    dfd = os.open(dest, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0), 0o600)
                except FileExistsError:
                    continue
                with os.fdopen(dfd, "wb") as df:
                    df.write(data)
                    df.flush()
                    os.fsync(df.fileno())
                os.chmod(dest, 0o600)
                return dest
        raise OSError("too many colliding filenames in receive directory")
    finally:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass


def pack_file_message(path, max_bytes=DEFAULT_FILE_MAX_BYTES):
    """Read a regular non-symlink local file within max_bytes and wrap it for encrypted transfer."""
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0)
    fd = os.open(path, flags)
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            raise ValueError("only regular files may be transferred")
        if st.st_size <= 0 or st.st_size > max_bytes:
            raise ValueError("file exceeds maximum transfer size")
        with os.fdopen(fd, "rb") as f:
            fd = -1
            data = f.read(max_bytes + 1)
    finally:
        if fd >= 0:
            os.close(fd)
    if not data or len(data) > max_bytes:
        raise ValueError("file exceeds maximum transfer size")
    meta = json.dumps(
        {
            "name": sanitize_filename(os.path.basename(path)),
            "size": len(data),
            "sha256": hashlib.sha256(data).hexdigest(),
        },
        separators=(",", ":"),
    ).encode("utf-8")
    return pack_message(FILE_MIME, struct.pack(">I", len(meta)) + meta + data)


def unpack_file_payload(data, max_bytes=DEFAULT_FILE_MAX_BYTES):
    if not data or len(data) < 5:
        return None
    meta_len = struct.unpack_from(">I", data, 0)[0]
    if meta_len < 2 or meta_len > 4096 or 4 + meta_len > len(data):
        return None
    try:
        meta = json.loads(data[4 : 4 + meta_len].decode("utf-8"))
    except (UnicodeDecodeError, ValueError):
        return None
    if not isinstance(meta, dict):
        return None
    name = meta.get("name")
    size = meta.get("size")
    digest = meta.get("sha256")
    file_bytes = data[4 + meta_len :]
    if not isinstance(name, str) or not isinstance(size, int) or not isinstance(digest, str):
        return None
    if size != len(file_bytes) or size <= 0 or size > max_bytes:
        return None
    if hashlib.sha256(file_bytes).hexdigest() != digest.lower():
        return None
    return name, file_bytes, digest.lower()


def parse_file_uris(raw_bytes):
    """Extract local file paths from a text/uri-list clipboard payload."""
    paths = []
    for line in raw_bytes.decode("utf-8", "replace").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parsed = urllib.parse.urlparse(line)
        if parsed.scheme != "file" or parsed.netloc not in ("", "localhost"):
            continue
        p = urllib.parse.unquote(parsed.path)
        if p and p not in paths:
            paths.append(p)
    return paths


def batch(paths, limit):
    """The files of one copy that may go: [] when they are too many or together too large."""
    if len(paths) > MAX_FILES_PER_COPY:
        config.log("refusing file batch: %d files exceeds limit %d" % (len(paths), MAX_FILES_PER_COPY))
        return []
    sizes = {}
    for path in paths:
        try:
            st = os.lstat(path)
        except OSError:
            continue
        if stat.S_ISREG(st.st_mode) and st.st_size > 0 and os.access(path, os.R_OK):
            sizes[path] = st.st_size
    if sum(sizes.values()) > limit:
        config.log("refusing file batch: total size exceeds limit %d bytes" % limit)
        return []
    return list(sizes)


def pack_message(mime, data):
    m = mime.encode("ascii")
    return bytes([len(m)]) + m + data


def unpack_message(blob, max_bytes=wire.MAX_BYTES):
    if not blob or len(blob) > max_bytes + 8192:
        return None
    n = blob[0]
    if 1 + n > len(blob):
        return None
    mime = blob[1 : 1 + n].decode("ascii", "replace")
    data = blob[1 + n :]
    if len(data) > max_bytes + 4096:
        return None
    if mime == FILE_MIME:
        return mime, data
    if len(data) > max_bytes:
        return None
    if not (mime.startswith("text/") or mime in ALLOWED_IMAGE_MIMES or mime in ALLOWED_RAW_TEXT_MIMES):
        return None
    return mime, data


def content_hash(mime, data):
    return hashlib.sha256(mime.encode("utf-8") + b"\0" + data).hexdigest()


class Echo:
    """Suppresses re-broadcasting a clipboard entry we just applied locally."""

    def __init__(self):
        self.last_set = None
        self.last_sent = None

    def should_send(self, h):
        return h != self.last_set and h != self.last_sent

    def sent(self, h):
        self.last_sent = h
        self.last_set = None

    def was_set(self, h):
        self.last_set = h
        self.last_sent = h


def files_mark(paths):
    """Tells one copy of files from another: changed files copied again are another one."""
    marks = []
    for path in paths:
        try:
            st = os.lstat(path)
        except OSError:
            continue
        marks.append((path, st.st_size, st.st_mtime_ns))
    return tuple(marks)


class FilesEcho:
    """One copy of files is announced twice where wl-clip-persist runs: by the program, then by the keeper."""

    def __init__(self):
        self.mark = None
        self.until = 0.0

    def is_new(self, mark, now):
        new = mark != self.mark or now >= self.until
        self.mark, self.until = mark, now + SAME_COPY_SECONDS
        return new
