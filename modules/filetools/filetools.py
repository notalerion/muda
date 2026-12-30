#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tools of the right click menu: rename many, pictures, PDF, films and sound, archives, who uses a file.

    filetools.py VERB        reads one JSON object from stdin, answers with one line of JSON
    filetools.py now VERB FILES...   the same without a window: unpack, turn-left, turn-right, pdf-smaller, mount

Verbs that answer: facts, preview, rename, undo, look, using, close. Verbs that work in the background, with one
notification that shows how far it is: pictures, pdf, media, unpack, pack, one.
The original files are never changed (except by rename, which can be undone) and nothing is ever overwritten.
Passwords arrive on stdin and leave through a pipe; they are never on a command line, in a file or in a message.
"""
import ctypes
import json
import os
import re
import resource
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HOME = Path.home()
STATE = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "muda"
CORES = os.cpu_count() or 2
PICTURES = {"jpg": "JPEG", "png": "PNG", "webp": "WebP", "avif": "AVIF", "heic": "HEIC"}
TARS = (".tar", ".tar.gz", ".tgz", ".tar.bz2", ".tbz2", ".tar.xz", ".txz", ".tar.zst", ".tzst", ".tar.lz4", ".tar.lzma")


class Wrong(Exception):
    """Something the user should read"""


# --- Files ---

def move(old, new):
    """Renames, but never over something that is there"""
    libc = ctypes.CDLL(None, use_errno=True)
    if libc.renameat2(-100, os.fsencode(old), -100, os.fsencode(new), 1) == 0:  # AT_FDCWD, RENAME_NOREPLACE
        return
    code = ctypes.get_errno()
    if code != 22:  # EINVAL: a file system that cannot promise it (some network ones)
        raise OSError(code, os.strerror(code), str(new))
    if os.path.lexists(new):
        raise FileExistsError(17, "File exists", str(new))
    os.rename(old, new)


def ending(name):
    """The ending with its dot; .tar.gz counts as one"""
    low = name.lower()
    for tar in TARS:
        if low.endswith(tar) and len(low) > len(tar):
            return name[-len(tar):]
    return os.path.splitext(name)[1]


def place(made, folder, name):
    """Puts something we made beside the original, under a name that is free"""
    end = "" if os.path.isdir(made) else ending(name)
    stem = name[:len(name) - len(end)] if end else name
    for n in range(1, 10000):
        target = Path(folder) / (name if n == 1 else f"{stem} ({n}){end}")
        try:
            move(made, target)
            return target
        except FileExistsError:
            continue
    raise Wrong("No free name")


class Bench:
    """A hidden folder beside the result: same disk, so the finished thing only gets a name. Goes away with us.

    The programs see plain names of ours in there, so a file called "-rf" or "a[1].jpg" cannot be taken for an option."""

    def __init__(self, folder):
        try:
            self.path = Path(tempfile.mkdtemp(prefix=".muda-", dir=folder))
        except OSError:
            raise Wrong(f"Nothing can be written in {folder}") from None

    def __enter__(self):
        return self

    def __exit__(self, *_):
        shutil.rmtree(self.path, ignore_errors=True)

    def link(self, file, name="in"):
        path = self.path / f"{name}{ending(Path(file).name).lower()}"
        path.symlink_to(Path(file).absolute())
        return path


# --- Notifications ---

class Notice:
    """One notification from the start to the end, with buttons"""

    def __init__(self, title, icon):
        self.title, self.icon, self.id, self.last = title, icon, 0, 0.0
        self.monitor = None
        self.quiet = False  # swiped away by the user: silent until the end
        self.lock = threading.Lock()

    def send(self, title, text, actions=(), timeout=0):
        quote = lambda s: json.dumps(str(s), ensure_ascii=False)
        safe = text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
        words = [w for a in actions for w in a]
        done = subprocess.run(
            ["gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications",
             "--method", "org.freedesktop.Notifications.Notify", quote("Files"), str(self.id), quote(self.icon), quote(title), quote(safe),
             "[" + ", ".join(map(quote, words)) + "]" if words else "@as []", "@a{sv} {}", str(timeout)], capture_output=True, text=True)
        found = re.search(r"uint32 (\d+)", done.stdout)
        if found:
            self.id = int(found[1])

    def listen(self, heard):
        """heard(action) for the buttons of this notification; heard("") when it goes away"""
        self.monitor = subprocess.Popen(["gdbus", "monitor", "--session", "--dest", "org.freedesktop.Notifications"], stdout=subprocess.PIPE, text=True)

        def read():
            for line in self.monitor.stdout:
                found = re.search(r"\.(ActionInvoked|NotificationClosed) \(uint32 (\d+), (?:'([^']*)')?", line)
                if found and int(found[2]) == self.id:
                    self.quiet |= "uint32 2)" in line.rsplit(",", 1)[-1]  # reason 2: closed by the user
                    heard(found[3] or "")
        threading.Thread(target=read, daemon=True).start()

    def progress(self, share, text=""):
        with self.lock:
            now = time.monotonic()
            if self.quiet or now - self.last < 1:
                return
            self.last = now
        part = f"{int(share * 100)} %" if share is not None else ""
        self.send(self.title, " · ".join(p for p in (part, text) if p), [("stop", "Stop")])


class Job:
    """Work in the background: notification, Stop, and the end"""

    def __init__(self, title, icon):
        self.notice = Notice(title, icon)
        self.running, self.stopped = set(), False
        self.made, self.problems = [], []
        self.lock = threading.Lock()

    def stop(self):
        self.stopped = True
        with self.lock:
            for process in self.running:
                process.terminate()

    def run(self, command, secret=None, lines=None, cwd=None, fine=(0,)):
        """Runs a program to its end; lines(text) gets what it says meanwhile. Returns what it said"""
        if self.stopped:
            raise Wrong("Stopped")

        def cage():
            resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
            os.nice(5)
        process = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, cwd=cwd, preexec_fn=cage)
        with self.lock:
            self.running.add(process)
        try:
            # Twice: packing asks to repeat it. Always something, or the program would wait for ever
            process.stdin.write(f"{secret or ''}\n".encode() * 2)
            process.stdin.close()
        except BrokenPipeError:
            pass
        said = b""
        while part := process.stdout.read1(65536):
            said = (said + part)[-200000:]
            if lines:
                lines(part.decode(errors="replace"))
        process.wait()
        with self.lock:
            self.running.discard(process)
        if self.stopped:
            raise Wrong("Stopped")
        said = said.decode(errors="replace")
        if process.returncode not in fine:
            raise Wrong(problem(said))
        return said

    def each(self, files, work, at_once):
        """work(file, share) for each; one that fails does not stop the others"""
        shares = dict.fromkeys(range(len(files)), 0.0)

        def told(n, share):
            shares[n] = share
            text = f"{sum(s >= 1 for s in shares.values())} of {len(files)}" if len(files) > 1 else Path(files[0]).name
            self.notice.progress(sum(shares.values()) / len(files), text)

        def one(n):
            try:
                made = work(files[n], lambda share: told(n, min(share, 0.99)))
                with self.lock:
                    self.made += made if isinstance(made, list) else [made]
            except (Wrong, OSError) as e:
                if not self.stopped:
                    with self.lock:
                        self.problems.append(f"{Path(files[n]).name}: {e.strerror if isinstance(e, OSError) else e}")
            told(n, 1.0)
        with ThreadPoolExecutor(max(1, min(at_once, len(files)))) as pool:
            list(pool.map(one, range(len(files))))

    def finish(self, done):
        # The popup of a long job is gone by now, and writing on it would not bring it back: the last word is a new one
        if self.notice.monitor:
            self.notice.monitor.kill()
        subprocess.run(["gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications",
                        "--method", "org.freedesktop.Notifications.CloseNotification", str(self.notice.id)], capture_output=True)
        self.notice.id = 0
        if self.stopped:
            self.notice.send("Stopped", "The original files are as they were.", timeout=5000)
            return
        title = done if self.made else "That did not work"
        text = [self.made[0].name if len(self.made) == 1 else f"{len(self.made)} new files"] if self.made else []
        text += self.problems[:3] + ([f"and {len(self.problems) - 3} more"] if len(self.problems) > 3 else [])
        answer = threading.Event()

        def heard(action):
            if action == "show" and self.made:
                show(self.made[0])
            elif action == "open" and self.made:
                subprocess.Popen(["gio", "open", str(self.made[0])], start_new_session=True)
            answer.set()
        self.notice.listen(heard)
        time.sleep(0.2)  # until the monitor listens
        self.notice.send(title, "\n".join(text), [("open", "Open"), ("show", "Show in folder")] if self.made else [])
        answer.wait(120)


def problem(said):
    """The line of a program that says what is wrong, in words of ours where we know it"""
    low = said.lower()
    if "wrong password" in low or "invalid password" in low or "encrypted archive" in low:
        return "The password is wrong or missing"
    if "no space left" in low:
        return "The disk is full"
    found = [line.strip() for line in said.splitlines() if line.strip() and "VIPS-WARNING" not in line]
    best = [line for line in found if re.search(r"error|invalid|cannot|can't|not |unable|fail", line, re.I)]
    text = (best or found or ["No answer"])[-1]
    return re.sub(r"\S*/\.muda-[^/\s]+/", "", text)[:160]


def show(path):
    """The folder in the file manager, with the file marked"""
    subprocess.Popen([str(Path(__file__).resolve().parent.parent / "files/open"), "--select", str(Path(path).absolute())], start_new_session=True)


def background(ask, title, icon, done, work):
    """Answers at once; the work goes on without the window"""
    say({"ok": True})
    if os.fork():
        os._exit(0)
    os.setsid()
    null = os.open(os.devnull, os.O_RDWR)
    for n in (0, 1, 2):
        os.dup2(null, n)
    job = Job(title, icon)
    signal.signal(signal.SIGTERM, lambda *_: job.stop())
    job.notice.listen(lambda action: job.stop() if action == "stop" else None)
    try:
        work(job, ask)
    except (Wrong, OSError) as e:
        job.problems.append(str(e))
    except Exception as e:  # never silent: the window is already gone
        job.problems.append(f"{type(e).__name__}: {e}")
    try:
        job.finish(done)
    finally:
        if job.notice.monitor:
            job.notice.monitor.kill()
        os._exit(0)


# --- Rename ---

def new_name(name, folder, n, count, rule, when):
    """What a file is called after the rule. rule: { way: "replace" | "pattern", find, put, regex, exact, first, start, caps, part }"""
    end = "" if folder else ending(name)
    stem = name[:len(name) - len(end)] if end else name
    part = rule.get("part", "name")
    text = {"name": stem, "ending": end[1:], "both": name}[part]
    if rule.get("way") == "pattern":
        pattern = rule.get("put", "")
        if pattern:
            number = str(int(rule.get("start", 1)) + n)
            width = len(str(int(rule.get("start", 1)) + count - 1))
            pattern = re.sub("#+", lambda m: number.zfill(max(len(m[0]), width if len(m[0]) > 1 else 1)), pattern) if "#" in pattern \
                else f"{pattern} {number.zfill(width)}" if count > 1 and "{name}" not in pattern else pattern
            text = pattern.replace("{name}", stem).replace("{date}", time.strftime("%Y-%m-%d", time.localtime(when)))
            part = "name"
    elif rule.get("find"):
        find = rule["find"] if rule.get("regex") else re.escape(rule["find"])
        put = rule.get("put", "")
        put = re.sub(r"\$(\d)", r"\\g<\1>", put.replace("\\", "\\\\")) if rule.get("regex") else put.replace("\\", "\\\\")
        try:
            text = re.sub(find, put, text, count=1 if rule.get("first") else 0, flags=0 if rule.get("exact") else re.I)
        except (re.error, IndexError) as e:
            raise Wrong(f"This pattern cannot be read: {e}") from None
    caps = {"lower": str.lower, "upper": str.upper, "title": lambda t: re.sub(r"[^\W_]+", lambda m: m[0][:1].upper() + m[0][1:].lower(), t),
            "first": lambda t: t[:1].upper() + t[1:].lower()}.get(rule.get("caps", ""))
    text = caps(text) if caps else text
    if part == "both":
        return text.strip()
    if part == "ending":
        return f"{stem}.{text}" if text else stem
    return text.strip() + end


def preview(ask):
    paths = [Path(p) for p in ask["files"]]
    rule = ask.get("rule", {})
    items, seen = [], {}
    leaving = {str(p) for p in paths}
    for n, path in enumerate(paths):
        try:
            info = path.lstat()
        except OSError:
            items.append({"from": str(path), "name": path.name, "to": path.name, "problem": "It is gone"})
            continue
        to = new_name(path.name, stat.S_ISDIR(info.st_mode), n, len(paths), rule, info.st_mtime)
        wrong = ""
        if to in ("", ".", "..") or "/" in to or "\0" in to:
            wrong = "Not a name"
        elif len(os.fsencode(to)) > 255:
            wrong = "Too long"
        target = str(path.parent / to)
        if not wrong and target in seen:
            wrong = "Two files would have this name"
            items[seen[target]]["problem"] = wrong
        elif not wrong and to != path.name and target not in leaving and os.path.lexists(target):
            wrong = "This name is taken"
        seen.setdefault(target, n)
        items.append({"from": str(path), "name": path.name, "to": to, "problem": wrong})
    return {"ok": True, "items": items, "changes": sum(i["to"] != i["name"] for i in items), "problems": sum(bool(i["problem"]) for i in items)}


def carry_out(pairs):
    """All or nothing. Names that swap go through a name in between"""
    olds = {old for old, _ in pairs}
    steps = []
    for n, (old, new) in enumerate(pairs):
        if new in olds:
            between = str(Path(old).parent / f".muda-rename-{os.getpid()}-{n}")
            steps.append((old, between))
        else:
            steps.append((old, new))
    steps += [(steps[n][1], new) for n, (_, new) in enumerate(pairs) if steps[n][1] != new]
    done = []
    try:
        for old, new in steps:
            move(old, new)
            done.append((old, new))
    except OSError as e:
        left = 0
        for old, new in reversed(done):
            try:
                move(new, old)
            except OSError:
                left += 1
        raise Wrong(f"{Path(e.filename or old).name}: {e.strerror}. " + ("Nothing was renamed." if not left else f"{left} files keep a new name.")) from None


def undo_file():
    return STATE / "rename-undo.json"


def rename(ask):
    seen = preview(ask)
    if seen["problems"]:
        raise Wrong("Some names do not work yet")
    # Deep ones first: the folder above may get a new name too
    pairs = [(i["from"], str(Path(i["from"]).parent / i["to"])) for i in seen["items"] if i["to"] != i["name"]]
    pairs.sort(key=lambda p: -p[0].count("/"))
    carry_out(pairs)
    STATE.mkdir(parents=True, exist_ok=True)
    try:
        kept = json.loads(undo_file().read_text())["done"]
    except (OSError, ValueError, KeyError):
        kept = []
    new = undo_file().with_suffix(".new")
    new.write_text(json.dumps({"version": 1, "done": [*kept[-9:], {"time": int(time.time()), "pairs": pairs}]}))
    new.replace(undo_file())
    where = {old: new for old, new in pairs}
    return {"ok": True, "count": len(pairs), "files": [where.get(f, f) for f in ask["files"]]}


def undo(_ask):
    try:
        kept = json.loads(undo_file().read_text())["done"]
        last = kept.pop()
    except (OSError, ValueError, KeyError, IndexError):
        raise Wrong("There is nothing to undo") from None
    pairs = [(new, old) for old, new in reversed(last["pairs"])]
    levels = {}
    for pair in pairs:  # folders first, then what is in them
        levels.setdefault(pair[1].count("/"), []).append(pair)
    done = []
    try:
        for level in sorted(levels):
            carry_out(levels[level])
            done.append(levels[level])
    except Wrong:
        for level in reversed(done):  # all or nothing, over the folders too
            carry_out([(old, new) for new, old in reversed(level)])
        raise
    undo_file().write_text(json.dumps({"version": 1, "done": kept}))
    return {"ok": True, "count": len(pairs), "files": [old for old, _ in last["pairs"]]}


# --- Pictures ---

def picture(job, file, share, o):
    kind = o.get("format") or ending(file).lower().lstrip(".").replace("jpeg", "jpg").replace("heif", "heic")
    if kind not in PICTURES:
        kind = "png"
    quality = int(o.get("quality", 80))
    turn = int(o.get("turn", 0)) % 360
    size = o.get("size") or {}  # { side } the longer side, or { percent }
    with Bench(Path(file).parent) as bench:
        source, out = bench.link(file), bench.path / f"out.{kind}"
        if shutil.which("vips"):
            keep = ",keep=icc" if o.get("clean") else ""
            how = {"jpg": f"Q={quality},optimize_coding,interlace", "webp": f"Q={quality},effort=4", "png": "compression=9",
                   "avif": f"Q={max(10, quality - 20)},compression=av1,effort=4", "heic": f"Q={max(10, quality - 20)},compression=hevc"}[kind]
            target = f"{out}[{how}{keep}]"
            side = int(size.get("side") or 0)
            if size.get("percent"):
                sides = [int(re.findall(r"\d+", job.run(["vipsheader", "-f", field, str(source)]))[-1]) for field in ("width", "height")]
                side = max(1, round(max(sides) * int(size["percent"]) / 100))
            first = str(bench.path / "turned.v") if turn else target
            if side:
                job.run(["vips", "thumbnail", str(source), first, str(side), "--height", str(side), "--size", "down"])
            else:
                job.run(["vips", "autorot", str(source), first])
            share(0.6)
            if turn:
                job.run(["vips", "rot", first, target, f"d{turn}"])
        elif shutil.which("magick"):
            command = ["magick", str(source), "-auto-orient"]
            command += ["-rotate", str(turn)] if turn else []
            command += ["-resize", f"{size['side']}x{size['side']}>"] if size.get("side") else ["-resize", f"{int(size['percent'])}%"] if size.get("percent") else []
            job.run([*command, *(["-strip"] if o.get("clean") else []), "-quality", str(quality), str(out)])
        else:
            raise Wrong("libvips or ImageMagick is missing")
        return place(out, Path(file).parent, Path(file).stem + f".{kind}")


def pictures(job, ask):
    os.environ["VIPS_CONCURRENCY"] = "1" if len(ask["files"]) > 1 else str(min(CORES, 8))
    # One for each core, but a big picture needs memory
    job.each(ask["files"], lambda f, share: picture(job, f, share, ask), min(CORES, 8))


# --- PDF ---

def pdf(job, ask):
    if not shutil.which("qpdf"):
        raise Wrong("qpdf is missing")
    files, way = ask["files"], ask["way"]
    fine = (0, 3)  # 3: done, with a remark about the file
    if way == "join":
        with Bench(Path(files[0]).parent) as bench:
            job.notice.progress(None, f"{len(files)} files")
            links = [str(bench.link(f, f"in{n}")) for n, f in enumerate(files)]
            job.run(["qpdf", "--empty", "--pages", *links, "--", str(bench.path / "out.pdf")], fine=fine)
            job.made.append(place(bench.path / "out.pdf", Path(files[0]).parent, (ask.get("name") or f"{Path(files[0]).stem} joined") + ".pdf"))
        return

    def split(file, share):
        with Bench(Path(file).parent) as bench:
            source, made = str(bench.link(file)), bench.path / f"{Path(file).stem} pages"
            made.mkdir()
            ranges = [r.strip() for r in str(ask.get("ranges", "")).split(",") if r.strip()]
            if any(not re.fullmatch(r"\d+(\s*-\s*\d+)?", r) for r in ranges):
                raise Wrong("Pages are written like 1-3, 5, 8-10")
            if not ranges:
                job.run(["qpdf", source, f"--split-pages={max(1, int(ask.get('every', 1)))}", str(made / "page.pdf")], fine=fine)
            for n, pages in enumerate(ranges):
                pages = pages.replace(" ", "")
                job.run(["qpdf", source, "--pages", ".", pages, "--", str(made / f"pages {pages}.pdf")], fine=fine)
                share((n + 1) / len(ranges))
            return place(made, Path(file).parent, made.name)

    def smaller(file, share):
        with Bench(Path(file).parent) as bench:
            out = bench.path / "out.pdf"
            job.run(["qpdf", str(bench.link(file)), "--object-streams=generate", "--recompress-flate", "--compression-level=9", "--optimize-images",
                     f"--jpeg-quality={int(ask.get('quality', 60))}", str(out)], fine=fine)
            if out.stat().st_size > os.stat(file).st_size * 0.97:
                raise Wrong("It cannot get smaller")
            return place(out, Path(file).parent, f"{Path(file).stem} small.pdf")
    job.each(files, split if way == "split" else smaller, min(CORES, 4))


# --- Films and sound ---

FILMS = {"mp4": ["-c:v", "libx264", "-preset", "medium", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart"],
         "webm": ["-c:v", "libsvtav1", "-preset", "8", "-pix_fmt", "yuv420p10le", "-c:a", "libopus", "-b:a", "128k"],
         "mkv": ["-c:v", "libx265", "-preset", "medium", "-c:a", "copy"]}
SOUNDS = {"mp3": ["-c:a", "libmp3lame", "-q:a", "2"], "m4a": ["-c:a", "aac", "-b:a", "192k"], "opus": ["-c:a", "libopus", "-b:a", "128k"],
          "flac": ["-c:a", "flac"], "wav": ["-c:a", "pcm_s16le"]}
CRF = {"mp4": (20, 25, 30), "webm": (28, 36, 44), "mkv": (22, 27, 32)}


def probe(file):
    done = subprocess.run(["ffprobe", "-v", "error", "-protocol_whitelist", "file,pipe", "-show_entries", "format=duration:stream=codec_type,width,height:stream_disposition=attached_pic", "-of", "json",
                           f"file:{file}"], capture_output=True, text=True, timeout=20)
    try:
        said = json.loads(done.stdout)
    except ValueError:
        return {}
    films = [s for s in said.get("streams", []) if s.get("codec_type") == "video" and not s.get("disposition", {}).get("attached_pic")]
    return {"seconds": float(said.get("format", {}).get("duration", 0) or 0), "film": bool(films), "height": films[0].get("height", 0) if films else 0,
            "sound": any(s.get("codec_type") == "audio" for s in said.get("streams", []))}


def media(job, ask):
    if not shutil.which("ffmpeg"):
        raise Wrong("ffmpeg is missing")
    kind, start, stop = ask.get("format", ""), float(ask.get("start") or 0), float(ask.get("stop") or 0)

    def work(file, share):
        facts = probe(file)
        to = kind or ending(file).lstrip(".").lower()
        with Bench(Path(file).parent) as bench:
            out = bench.path / f"out.{to}"
            command = ["ffmpeg", "-hide_banner", "-nostdin", "-y", "-protocol_whitelist", "file,pipe"]
            command += ["-ss", str(start)] if start else []
            command += ["-to", str(stop)] if stop else []
            command += ["-i", str(bench.link(file))]
            if not kind and not ask.get("exact"):
                command += ["-map", "0", "-c", "copy", "-avoid_negative_ts", "make_zero"]
            elif to in SOUNDS:
                if not facts.get("sound"):
                    raise Wrong("There is no sound in it")
                command += ["-vn", *SOUNDS[to]]
            else:
                to = to if to in FILMS else "mp4"
                out = bench.path / f"out.{to}"
                command += [*FILMS[to], "-crf", str(CRF[to][int(ask.get("small", 0))])]
                height = int(ask.get("height") or 0)
                command += ["-vf", f"scale=-2:{height}"] if height and height < facts.get("height", 0) else []
            whole = max(0.1, (stop or facts.get("seconds", 0)) - start)

            def lines(text):
                for at in re.findall(r"out_time_us=(\d+)", text)[-1:]:
                    share(int(at) / 1e6 / whole)
            job.run([*command, "-progress", "pipe:1", "-nostats", str(out)], lines=lines)
            if not out.exists() or not out.stat().st_size:
                raise Wrong("Nothing came out")
            return place(out, Path(file).parent, f"{Path(file).stem}{' cut' if start or stop else ''}.{to}")
    job.each(ask["files"], work, 1)  # ffmpeg uses all cores by itself


# --- Archives ---

def is_tar(path):
    return str(path).lower().endswith(TARS)


def seven(verb, path, *more):
    return ["7z", verb, "-spd", "-bd" if verb == "l" else "-bsp1", *more, "--", str(path)]


def contents(path, secret=""):
    """[{ path, dir, size, time }], and whether files in it need a password"""
    if is_tar(path):
        import tarfile
        try:
            with tarfile.open(path) as tar:
                return [{"path": m.name.removeprefix("./"), "dir": m.isdir(), "size": m.size, "time": int(m.mtime * 1000)} for m in tar if m.name != "."], False
        except (tarfile.TarError, OSError, EOFError) as e:
            raise Wrong(f"It cannot be read: {e}") from None
    if not shutil.which("7z"):
        raise Wrong("7-Zip is missing")
    with tempfile.TemporaryDirectory(prefix="muda-") as folder:
        link = Path(folder) / "archive"
        link.symlink_to(Path(path).absolute())
        done = subprocess.run(seven("l", link, "-slt", "-sccUTF-8"), input=f"{secret}\n", capture_output=True, text=True, errors="replace", timeout=120)
    if done.returncode:
        raise Wrong(problem(done.stdout + done.stderr))
    out, locked = [], False
    for block in done.stdout.split("----------\n", 1)[-1].split("\n\n"):
        f = dict(line.split(" = ", 1) for line in block.splitlines() if " = " in line)
        if "Path" not in f:
            continue
        locked |= f.get("Encrypted") == "+"
        try:
            when = int(time.mktime(time.strptime(f.get("Modified", "")[:19], "%Y-%m-%d %H:%M:%S")) * 1000)
        except (ValueError, OverflowError):
            when = 0
        size = f.get("Size", "")
        out.append({"path": f["Path"], "dir": f.get("Folder") == "+" or f.get("Attributes", "").startswith("D"), "size": int(size) if size.isdigit() else 0, "time": when})
    return out, locked


def look(ask):
    path = ask["files"][0]
    try:
        items, locked = contents(path, ask.get("password", ""))
    except Wrong as e:
        if "password" in str(e):
            return {"ok": False, "locked": True, "error": str(e) if ask.get("password") else ""}
        raise
    return {"ok": True, "locked": locked, "items": items[:20000], "count": len(items), "size": sum(i["size"] for i in items)}


def safe(items, folder):
    """An archive from outside may want to write somewhere else, or fill the disk"""
    for item in items:
        if item["path"].startswith("/") or ".." in item["path"].split("/"):
            raise Wrong("This archive wants to write outside its folder. It was not unpacked.")
    if sum(i["size"] for i in items) > shutil.disk_usage(folder).free * 0.95:
        raise Wrong("There is not enough room on the disk")


def tame(folder):
    """Links that lead out of the folder go away, and everything can be opened and deleted by its owner"""
    root, cut = os.path.realpath(folder), 0
    for at, folders, files in os.walk(folder):
        for name in folders + files:
            path = os.path.join(at, name)
            if os.path.islink(path):
                if not os.path.realpath(path).startswith(root + os.sep):
                    os.unlink(path)
                    cut += 1
            elif os.path.isdir(path):
                os.chmod(path, stat.S_IMODE(os.stat(path).st_mode) & 0o777 | 0o700)
            elif os.path.isfile(path):
                os.chmod(path, stat.S_IMODE(os.stat(path).st_mode) & 0o777 | 0o600)
    return cut


def unpack_into(job, file, made, secret, share, only=None):
    items, locked = contents(file, secret)
    if locked and not secret:
        raise Wrong("It has a password")
    safe(items, made.parent)
    with tempfile.TemporaryDirectory(prefix="muda-") as folder:
        link = Path(folder) / f"archive{ending(Path(file).name).lower()}"
        link.symlink_to(Path(file).absolute())
        if is_tar(file):
            chosen = ["--", re.sub(r"([*?\[\]\\])", r"\\\1", only)] if only else []
            job.run(["bsdtar", "-x", "--no-same-owner", "-f", str(link), "-C", str(made), *chosen])
        else:
            command = ["7z", "x", "-spd", "-bsp1", "-y", f"-o{made}", "--", str(link), *([only] if only else [])]
            job.run(command, secret=secret, lines=lambda text: [share(int(p) / 100) for p in re.findall(r"(\d+)%", text)[-1:]])
    if tame(made):
        job.problems.append("Links that lead out of the folder were left out")


def unpack(job, ask):
    secret = ask.get("password", "")

    def work(file, share):
        name = Path(file).name
        stem = name[:len(name) - len(ending(name))] or name
        target = Path(ask.get("to") or Path(file).parent)
        with Bench(target) as bench:
            made = bench.path / "out"
            made.mkdir()
            unpack_into(job, file, made, secret, share)
            inside = list(made.iterdir())
            if not inside:
                raise Wrong("It is empty")
            # One thing in it does not need a folder of its own; a hidden one gets it, or a .zshenv would lie in the home folder unseen
            alone = len(inside) == 1 and not inside[0].name.startswith(".")
            return place(inside[0], target, inside[0].name) if alone else place(made, target, stem)
    job.each(ask["files"], work, 2)


def one(job, ask):
    """Opens one file out of an archive, as a copy that can only be read"""
    runtime = Path(os.environ.get("XDG_RUNTIME_DIR") or tempfile.gettempdir())
    cutoff = time.time() - 86400
    for old in runtime.glob("muda-look-*"):
        try:
            if old.stat().st_mtime < cutoff:
                shutil.rmtree(old, ignore_errors=True)
        except OSError:
            pass
    folder = Path(tempfile.mkdtemp(prefix="muda-look-", dir=runtime))
    unpack_into(job, ask["files"][0], folder, ask.get("password", ""), lambda _share: None, only=ask["item"])
    path = folder / ask["item"]
    if not path.is_file():
        raise Wrong("It is not in the archive")
    path.chmod(0o400)
    subprocess.Popen(["gio", "open", str(path)], start_new_session=True)
    os._exit(0)


def pack(job, ask):
    files, kind, secret = [Path(f) for f in ask["files"]], ask.get("format", "zip"), ask.get("password", "")
    if len({f.name for f in files}) < len(files):
        raise Wrong("Two of them have the same name")
    name = (ask.get("name") or (files[0].stem if len(files) == 1 else files[0].parent.name) or "Archive").replace("/", "-")
    with Bench(files[0].parent) as bench:
        out = bench.path / f"out.{kind}"
        job.notice.progress(0, name)
        if kind == "tar.zst":
            if secret:
                raise Wrong("This format has no password")
            places = [w for f in files for w in ("-C", str(f.parent.absolute()), f"./{f.name}")]
            job.run(["bsdtar", "-c", "--zstd", "--options", f"zstd:threads={CORES}", "-f", str(out), *places])
        else:
            level = {"fast": "1", "best": "9"}.get(ask.get("level", ""), "5")
            command = ["7z", "a", f"-t{kind}", "-spd", "-bsp1", "-y", f"-mx={level}", "-mmt=on"]
            if secret:
                command += ["-p", "-mem=AES256" if kind == "zip" else "-mhe=on"]
            job.run([*command, "--", str(out), *(str(f.absolute()) for f in files)], secret=secret,
                    lines=lambda text: [job.notice.progress(int(p) / 100, name) for p in re.findall(r"(\d+)%", text)[-1:]])
        job.made.append(place(out, files[0].parent, f"{name}.{kind}"))


def mount(job, ask):
    """An ISO as a drive, read only. The drive goes away with "Eject"."""
    for file in ask["files"]:
        said = job.run(["udisksctl", "loop-setup", "--read-only", "--file", str(Path(file).absolute())])
        found = re.search(r"/dev/loop\d+", said)
        if not found:
            raise Wrong(problem(said))
        for _ in range(20):  # the desktop may mount it by itself
            time.sleep(0.1)
            where = subprocess.run(["lsblk", "-rno", "MOUNTPOINT", found[0]], capture_output=True, text=True).stdout.strip()
            if where:
                break
        else:
            where = job.run(["udisksctl", "mount", "--block-device", found[0]]).split(" at ", 1)[-1].strip().rstrip(".")
        job.made.append(Path(where.splitlines()[0].replace("\\x20", " ")))


# --- Who uses it ---

def started(pid):
    return Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()[19]


def using(ask):
    targets = [os.path.realpath(f) for f in ask["files"]]

    def ours(path):
        return next((path for t in targets if path == t or path.startswith(t.rstrip("/") + "/")), None)
    found, closed = [], 0
    for entry in os.scandir("/proc"):
        if not entry.name.isdigit() or int(entry.name) == os.getpid():
            continue
        base, hits = f"/proc/{entry.name}", set()
        try:
            links = [f"{base}/cwd", f"{base}/exe", *(f"{base}/fd/{fd}" for fd in os.listdir(f"{base}/fd"))]
            for link in links:
                try:
                    hits.add(ours(os.readlink(link)))
                except OSError:
                    continue
            with open(f"{base}/maps") as maps:
                hits |= {ours(line.split(None, 5)[5].strip()) for line in maps if "/" in line}
            hits.discard(None)
            if hits:
                name = os.path.basename(os.readlink(f"{base}/exe")).removesuffix(" (deleted)")
                command = Path(f"{base}/cmdline").read_bytes().split(b"\0")
                if re.fullmatch(r"python[\d.]*|bash|sh|perl|node|ruby", name) and len(command) > 1 and command[1] and not command[1].startswith(b"-"):
                    name = f"{os.path.basename(os.fsdecode(command[1]))} ({name})"
                found.append({"pid": int(entry.name), "started": started(entry.name), "name": name, "files": sorted(hits)[:50]})
        except PermissionError:
            closed += 1
        except (OSError, IndexError):
            continue
    try:
        clients = json.loads(subprocess.run(["hyprctl", "-j", "clients"], capture_output=True, text=True, timeout=3).stdout)
    except (OSError, ValueError, subprocess.TimeoutExpired):
        clients = []
    for f in found:
        window = next((c for c in clients if c.get("pid") == f["pid"]), {})
        f["title"], f["app"] = window.get("title", ""), window.get("class", "")
    found.sort(key=lambda f: (not f["title"], f["name"].lower()))
    return {"ok": True, "found": found, "unseen": closed}


def close(ask):
    """Asks a program to end; the pid may belong to another one by now, so its start is compared"""
    pid = int(ask["pid"])
    try:
        if os.stat(f"/proc/{pid}").st_uid != os.getuid() or started(pid) != ask["started"]:
            raise Wrong("This program has already ended")
        os.kill(pid, signal.SIGTERM)
    except (FileNotFoundError, ProcessLookupError):
        pass
    return {"ok": True}


# --- What the windows need to know first ---

def facts(ask):
    out = []
    for file in ask["files"][:500]:
        path = Path(file)
        item = {"path": file, "name": path.name, "folder": path.is_dir(), "size": path.stat().st_size if path.is_file() else 0}
        if ask.get("deep") and len(ask["files"]) <= 30:
            if path.suffix.lower() == ".pdf" and shutil.which("qpdf"):
                done = subprocess.run(["qpdf", "--show-npages", str(path.absolute())], capture_output=True, text=True, timeout=20)
                item["pages"] = int(done.stdout) if done.stdout.strip().isdigit() else 0
            elif ask["deep"] == "media" and shutil.which("ffprobe"):
                item |= probe(file)
        out.append(item)
    tools = {t: bool(shutil.which(t)) for t in ("vips", "magick", "qpdf", "ffmpeg", "7z", "bsdtar")}
    return {"ok": True, "items": out, "tools": tools}


ANSWERS = {"facts": facts, "preview": preview, "rename": rename, "undo": undo, "look": look, "using": using, "close": close}
WORKS = {"pictures": ("Changing pictures", "image-x-generic", "Pictures are ready", pictures),
         "pdf": ("Working on PDF", "application-pdf", "PDF is ready", pdf),
         "media": ("Converting", "video-x-generic", "Ready", media),
         "unpack": ("Unpacking", "package-x-generic", "Unpacked", unpack),
         "pack": ("Packing", "package-x-generic", "Packed", pack),
         "mount": ("Opening the disc image", "media-optical", "The disc image is open", mount),
         "one": ("Opening", "package-x-generic", "", one)}
NOW = {"unpack": ("unpack", {}), "mount": ("mount", {}), "turn-left": ("pictures", {"turn": 270, "quality": 92}), "turn-right": ("pictures", {"turn": 90, "quality": 92}),
       "pdf-smaller": ("pdf", {"way": "smaller"})}


def say(answer):
    print(json.dumps(answer), flush=True)


def main():
    if sys.argv[1:2] == ["now"] and sys.argv[2] in NOW and sys.argv[3:]:
        verb, ask = NOW[sys.argv[2]]
        ask = {**ask, "files": [os.path.abspath(f) for f in sys.argv[3:]]}
    elif len(sys.argv) == 2 and sys.argv[1] in ANSWERS | WORKS:
        verb, ask = sys.argv[1], json.loads(sys.stdin.readline())
    else:
        sys.exit(__doc__)
    try:
        if verb in WORKS:
            background(ask, *WORKS[verb])
        say(ANSWERS[verb](ask))
    except Wrong as e:
        say({"ok": False, "error": str(e)})
    except (OSError, subprocess.TimeoutExpired) as e:
        say({"ok": False, "error": getattr(e, "strerror", None) or "It took too long"})


if __name__ == "__main__":
    main()
