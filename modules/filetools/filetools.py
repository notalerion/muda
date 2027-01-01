#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tools of the right click menu: rename many, pictures, PDF, films and sound, archives, who uses a file.

    filetools.py VERB        reads one JSON object from stdin, answers with one line of JSON
    filetools.py now VERB FILES...   the same without a window: unpack, turn-left, turn-right, pdf-smaller, mount, background

Verbs that answer: facts, preview, rename, undo, look, using, close, and program-VERB of programs.py. Verbs that work in the background, with one
notification that shows how far it is: pictures, pdf, media, unpack, pack, one.
The original files are never changed (except by rename, which can be undone) and nothing is ever overwritten.
Passwords arrive on stdin and leave through a pipe; they are never on a command line, in a file or in a message.
"""
import contextlib
import filecmp
import json
import os
import re
import resource
import secrets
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

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import hooks  # noqa: E402
import programs  # noqa: E402
from notice import Notice, notifications  # noqa: E402
from programs import Wrong  # noqa: E402

UNDO = hooks.state_dir() / "rename-undo.json"
CORES = os.cpu_count() or 2
PICTURES = ("jpg", "png", "webp", "avif", "heic")
# https://doc.qt.io/qt-6/qimagereader.html#setAllocationLimit
MOST_IN_MEMORY = 256 * 1024 * 1024


# --- Files ---

def place(made, folder, name):
    """Puts something we made beside the original, under a name that is free"""
    return hooks.first_free(Path(folder) / name, lambda free: hooks.move(made, free), folder=os.path.isdir(made))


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
        path = self.path / f"{name}{hooks.ending(Path(file).name).lower()}"
        path.symlink_to(Path(file).absolute())
        return path


def remade(file, name, make):
    """make(bench, source, out) writes `out`, which gets `name` beside the file"""
    folder = Path(file).parent
    with Bench(folder) as bench:
        out = bench.path / f"out{hooks.ending(name)}"
        make(bench, bench.link(file), out)
        return place(out, folder, name)


def in_english():
    """problem() reads what a program says"""
    return {**os.environ, "LC_ALL": "C.UTF-8", "LANGUAGE": ""}


class Job:
    """Work in the background: notification, Stop, and the end"""

    def __init__(self, title, icon):
        self.notice = Notice("Files", title, icon)
        self.running, self.stopped = set(), False
        self.made, self.problems = [], []
        self.lock = threading.RLock()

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
        process = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, cwd=cwd, preexec_fn=cage, env=in_english())
        with self.lock:
            self.running.add(process)
        if self.stopped:
            process.terminate()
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
        notifications("CloseNotification", str(self.notice.id))
        self.notice.id = 0
        if self.stopped:
            self.notice.send("Stopped", "The original files are as they were.", timeout=5000)
            return
        title = done if self.made else "That did not work"
        text = [self.made[0].name if len(self.made) == 1 else f"{len(self.made)} new files"] if self.made else []
        text += self.problems[:3] + ([f"and {len(self.problems) - 3} more"] if len(self.problems) > 3 else [])
        if not self.made:
            self.notice.send(title, "\n".join(text))
            return
        answer = threading.Event()

        def heard(action):
            if action == "show":
                show(self.made[0])
            elif action == "open":
                subprocess.Popen(["gio", "open", str(self.made[0])], start_new_session=True)
            answer.set()
        self.notice.listen(heard)
        time.sleep(0.2)  # until the monitor listens
        self.notice.send(title, "\n".join(text), [("open", "Open"), ("show", "Show in folder")])
        if not answer.wait(120):
            self.notice.send(title, "\n".join(text))


def percent(share):
    """For the `lines` of a program that writes 42 %"""
    return lambda text: [share(int(p) / 100) for p in re.findall(r"(\d+)%", text)[-1:]]


LAST_DATE = 8.64e12  # https://tc39.es/ecma262/#sec-time-values-and-time-range
DAMAGED = "The archive is damaged or not complete"


def problem(said):
    """The line of a program that says what is wrong, in words of ours where we know it"""
    low = said.lower()
    if "wrong password" in low or "invalid password" in low or "encrypted archive" in low:
        return "The password is wrong or missing"
    if "no space left" in low:
        return "The disk is full"
    if re.search(r"crc failed|data error|headers error|unexpected end of (archive|data)|is not archive|cannot open the file as archive|zip decompression failed|truncated (tar archive|\w+ input)", low):
        return DAMAGED
    found = [line.strip() for line in said.splitlines() if line.strip() and not re.search(r"VIPS-WARNING|^\s*(Sub items|Open) Errors: |^\s*Archives with Errors: ", line)]
    best = [line for line in found if re.search(r"error|invalid|cannot|can't|not |unable|fail", line, re.I)]
    text = (best or found or ["No answer"])[-1]
    return re.sub(r"\S*/\.muda-[^/\s]+/", "", text)[:160]


def show(path):
    """The folder in the file manager, with the file marked"""
    subprocess.Popen([str(Path(__file__).resolve().parent.parent / "files/open"), "--select", str(Path(path).absolute())], start_new_session=True)


def background(ask, title, icon, done, work):
    """Answers at once; the work goes on without the window"""
    hooks.say({"ok": True})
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
    """What a file is called after the rule. rule: { way: "replace" | "pattern", find, put, regex, exact, start, caps, part }"""
    end = "" if folder else hooks.ending(name)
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
            text = re.sub(find, put, text, flags=0 if rule.get("exact") else re.I)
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


def only_capitals(old, new):
    """A stick (FAT, exFAT) finds the file itself under its name in other capitals; the list of the folder has only the real one"""
    old, new = Path(old), Path(new)
    try:
        return os.path.samestat(old.lstat(), new.lstat()) and new.name not in os.listdir(new.parent)
    except OSError:
        return False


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
        folder = stat.S_ISDIR(info.st_mode)
        to = new_name(path.name, folder, n, len(paths), rule, info.st_mtime)
        only_ending = not folder and to != path.name and to == hooks.ending(path.name)
        wrong = ""
        if only_ending or to in ("", ".", "..") or "/" in to or "\0" in to:
            wrong = "Not a name"
        elif len(os.fsencode(to)) > 255:
            wrong = "Too long"
        target = str(path.parent / to)
        if not wrong and target in seen:
            wrong = "Two files would have this name"
            items[seen[target]]["problem"] = wrong
        elif not wrong and to != path.name and target not in leaving and os.path.lexists(target) and not only_capitals(path, target):
            wrong = "This name is taken"
        seen.setdefault(target, n)
        items.append({"from": str(path), "name": path.name, "to": to, "problem": wrong})
    return {"ok": True, "items": items, "changes": sum(i["to"] != i["name"] for i in items), "problems": sum(bool(i["problem"]) for i in items)}


def carry_out(pairs):
    """All or nothing. Names that swap go through a name in between"""
    olds = {old for old, _ in pairs}
    steps = []
    for n, (old, new) in enumerate(pairs):
        if new in olds or only_capitals(old, new):
            between = str(Path(old).parent / f".muda-rename-{os.getpid()}-{n}")
            steps.append((old, between))
        else:
            steps.append((old, new))
    steps += [(steps[n][1], new) for n, (_, new) in enumerate(pairs) if steps[n][1] != new]
    done = []
    try:
        for old, new in steps:
            hooks.move(old, new)
            done.append((old, new))
    except OSError as e:
        left = 0
        for old, new in reversed(done):
            try:
                hooks.move(new, old)
            except OSError:
                left += 1
        raise Wrong(f"{Path(e.filename or old).name}: {e.strerror}. " + ("Nothing was renamed." if not left else f"{left} files keep a new name.")) from None


def renamed():
    """What can be undone, the last at the end"""
    try:
        return json.loads(hooks.read(UNDO))["done"]
    except (OSError, ValueError, KeyError):
        return []


def remember(done):
    hooks.write_json(UNDO, {"version": 1, "done": done[-10:]})


def which_file(path):
    info = os.lstat(path)
    return [info.st_dev, info.st_ino]


def rename(ask):
    seen = preview(ask)
    if seen["problems"]:
        raise Wrong("Some names do not work yet")
    # Deep ones first: the folder above may get a new name too
    pairs = [(i["from"], str(Path(i["from"]).parent / i["to"])) for i in seen["items"] if i["to"] != i["name"]]
    pairs.sort(key=lambda p: -p[0].count("/"))
    same = [which_file(old) for old, _ in pairs]
    carry_out(pairs)
    batch = str(time.time_ns())
    remember([*renamed(), {"id": batch, "time": int(time.time()), "pairs": pairs, "same": same}])
    where = {old: new for old, new in pairs}
    return {"ok": True, "id": batch, "count": len(pairs), "files": [where.get(f, f) for f in ask["files"]]}


def still_there(pairs, same):
    for now, _ in pairs:
        try:
            if which_file(now) == same[now]:
                continue
        except OSError:
            pass
        raise Wrong(f"{Path(now).name} was changed or moved since. Nothing was renamed.")


def undo(ask):
    done = renamed()
    last = next((batch for batch in done if ask.get("id") and batch.get("id") == ask["id"]), None)
    if not last:
        raise Wrong("There is nothing to undo")
    done.remove(last)
    same = {new: which for (_, new), which in zip(last["pairs"], last["same"])}
    pairs = [(new, old) for old, new in reversed(last["pairs"])]
    levels = {}
    for pair in pairs:  # folders first, then what is in them
        levels.setdefault(pair[1].count("/"), []).append(pair)
    back = []
    try:
        for level in sorted(levels):
            still_there(levels[level], same)
            carry_out(levels[level])
            back.append(levels[level])
    except Wrong:
        for level in reversed(back):  # all or nothing, over the folders too
            carry_out([(old, new) for new, old in reversed(level)])
        raise
    remember(done)
    where = {new: old for old, new in last["pairs"]}
    return {"ok": True, "count": len(pairs), "files": [where.get(f, f) for f in ask["files"]]}


# --- Pictures ---

def sides(job, source):
    return [int(re.findall(r"\d+", job.run(["vipsheader", "-f", field, str(source)]))[-1]) for field in ("width", "height")]


def by_vips(job, source, out, o, share):
    kind, quality, turn, size = out.suffix[1:], o["quality"], o["turn"], o["size"]
    modern = f"Q={max(10, quality - 20)}"
    how = {"jpg": f"Q={quality},optimize_coding,interlace", "webp": f"Q={quality},effort=4", "png": "compression=9",
           "avif": f"{modern},compression=av1,effort=4", "heic": f"{modern},compression=hevc"}[kind]
    target = f"{out}[{how}{',keep=icc' if o['clean'] else ''}]"
    side = size.get("side", 0)
    if "percent" in size:
        side = max(1, round(max(sides(job, source)) * size["percent"] / 100))
    first = str(out.with_name("turned.v")) if turn else target
    job.run(["vips", "thumbnail", str(source), first, str(side), "--height", str(side), "--size", "down"] if side else ["vips", "autorot", str(source), first])
    share(0.6)
    if turn:
        job.run(["vips", "rot", first, target, f"d{turn}"])


def picture(job, file, share, o):
    kind = o["format"] or hooks.ending(file).lower().lstrip(".").replace("jpeg", "jpg").replace("heif", "heic")
    if not shutil.which("vips"):
        raise Wrong("libvips is missing")
    return remade(file, f"{Path(file).stem}.{kind if kind in PICTURES else 'png'}", lambda _bench, source, out: by_vips(job, source, out, o, share))


def pictures(job, ask):
    ask = {"format": "", "turn": 0, "quality": 80, "size": {}, "clean": False, **ask}
    os.environ["VIPS_CONCURRENCY"] = "1" if len(ask["files"]) > 1 else str(min(CORES, 8))
    # One for each core, but a big picture needs memory
    job.each(ask["files"], lambda f, share: picture(job, f, share, ask), min(CORES, 8))


def shell(*words):
    """An answer of the running desktop"""
    try:
        pid = (Path(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}") / "muda-shell.up").read_text().strip()
        done = subprocess.run(["qs", "ipc", "--pid", pid, "call", *words], capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        raise Wrong("The desktop does not answer") from None
    if done.returncode or not done.stdout.strip():
        raise Wrong("The desktop does not answer")
    return done.stdout.strip()


def check_picture(job, file):
    try:
        width, height = sides(job, file)
        deep = "USHORT" in job.run(["vipsheader", "-f", "format", str(file)])
        fits = width * height * (8 if deep else 4) <= MOST_IN_MEMORY
        if fits:
            job.run(["vips", "thumbnail", str(file), str(file.with_name("small.png")), "64", "--fail-on", "error"])
    except (Wrong, IndexError):
        raise Wrong("This picture is damaged or cannot be read") from None
    if not fits:
        raise Wrong(f"{width} x {height} is too large for a background")


def kept_picture(job, file, folder):
    """A copy among the wallpapers: the original may be on a stick, or be deleted. The same picture is there only once"""
    if file.resolve().is_relative_to(folder.resolve()):
        with tempfile.TemporaryDirectory(prefix="muda-") as own:
            link = Path(own) / f"in{file.suffix.lower()}"
            link.symlink_to(file)
            check_picture(job, link)
        return file
    end = hooks.ending(file.name).lower()
    with Bench(folder) as bench:
        out = bench.path / f"copy{end}"
        shutil.copyfile(file, out)
        check_picture(job, out)
        name = file.name
        if end in (".heic", ".heif", ".avif"):
            source, out, name = out, bench.path / "out.jpg", f"{file.stem}.jpg"
            by_vips(job, source, out, {"quality": 95, "turn": 0, "size": {}, "clean": False}, lambda _share: None)
        there = folder / name
        if there.is_file() and filecmp.cmp(out, there, shallow=False):
            return there
        return place(out, folder, name)


def background_picture(job, ask):
    """On every screen, as Windows does it; one for a single screen is chosen in Settings"""
    folder = Path(shell("wallpaper", "folder"))
    if not folder.is_dir():
        raise Wrong(f"The folder of the wallpapers is not there: {folder}")
    shell("wallpaper", "wearEverywhere", str(kept_picture(job, Path(ask["files"][0]), folder)))
    job.notice.monitor.kill()
    os._exit(0)


# --- PDF ---

def pdf(job, ask):
    if not shutil.which("qpdf"):
        raise Wrong("qpdf is missing")
    files = ask["files"]

    def qpdf(*words):
        job.run(["qpdf", *map(str, words)], fine=(0, 3))  # 3: done, with a remark about the file

    def join(bench, first, out):
        others = [bench.link(f, f"in{n}") for n, f in enumerate(files[1:], 1)]
        qpdf("--empty", "--pages", first, *others, "--", out)

    def split(file, share):
        ranges = [r.replace(" ", "") for r in ask["ranges"].split(",") if r.strip()]
        if any(not re.fullmatch(r"\d+(-\d+)?", r) for r in ranges):
            raise Wrong("Pages are written like 1-3, 5, 8-10")
        count = pages(file)["pages"]
        if count and any(not 0 < int(n) <= count for r in ranges for n in r.split("-")):
            raise Wrong(f"It has the pages 1 to {count}")

        def make(_bench, source, out):
            out.mkdir()
            if not ranges:
                qpdf(source, "--split-pages=1", out / "page.pdf")
            for n, pages in enumerate(ranges, 1):
                qpdf(source, "--pages", ".", pages, "--", out / f"pages {pages}.pdf")
                share(n / len(ranges))
        return remade(file, f"{Path(file).stem} pages", make)

    def smaller(file, _share):
        def make(_bench, source, out):
            qpdf(source, "--object-streams=generate", "--recompress-flate", "--compression-level=9", "--optimize-images", f"--jpeg-quality={ask.get('quality', 60)}", out)
            if out.stat().st_size > os.stat(file).st_size * 0.97:
                raise Wrong("It cannot get smaller")
        return remade(file, f"{Path(file).stem} small.pdf", make)

    if ask["way"] == "join":
        job.notice.progress(None, f"{len(files)} files")
        job.made.append(remade(files[0], f"{Path(files[0]).stem} joined.pdf", join))
    else:
        job.each(files, split if ask["way"] == "split" else smaller, min(CORES, 4))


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
    start, stop = ask["start"], ask["stop"]

    def coded(to, facts):
        if to in SOUNDS:
            if not facts.get("sound"):
                raise Wrong("There is no sound in it")
            return ["-vn", *SOUNDS[to]]
        height = ask["height"]
        return [*FILMS[to], "-crf", str(CRF[to][ask["small"]]), *(["-vf", f"scale=-2:{height}"] if 0 < height < facts.get("height", 0) else [])]

    def work(file, share):
        facts = probe(file)
        same = not ask["format"] and not ask["exact"]
        to = ask["format"] or hooks.ending(file).lstrip(".").lower()
        if not same and to not in FILMS | SOUNDS:
            to = "mp4"
        how = ["-map", "0", "-c", "copy", "-avoid_negative_ts", "make_zero"] if same else coded(to, facts)
        whole = max(0.1, (stop or facts.get("seconds", 0)) - start)

        def lines(text):
            for at in re.findall(r"out_time_us=(\d+)", text)[-1:]:
                share(int(at) / 1e6 / whole)

        def make(_bench, source, out):
            job.run(["ffmpeg", "-hide_banner", "-nostdin", "-y", "-protocol_whitelist", "file,pipe", *(["-ss", str(start)] if start else []), *(["-to", str(stop)] if stop else []),
                     "-i", str(source), *how, "-progress", "pipe:1", "-nostats", str(out)], lines=lines)
            if not out.exists() or not out.stat().st_size:
                raise Wrong("Nothing came out")
        return remade(file, f"{Path(file).stem}{' cut' if start or stop else ''}.{to}", make)
    job.each(ask["files"], work, 1)  # ffmpeg uses all cores by itself


# --- Archives ---

def is_tar(path):
    return str(path).lower().endswith(hooks.TARS)


def seven(verb, path, *more):
    return ["7z", verb, "-spd", "-bd" if verb == "l" else "-bsp1", *more, "--", str(path)]


def tar_contents(path):
    import lzma
    import tarfile
    import zlib
    from compression import zstd

    @contextlib.contextmanager
    def opened():
        if not str(path).lower().endswith(".lz4"):
            with tarfile.open(path) as tar:
                yield tar
            return
        with open(path, "rb") as file, subprocess.Popen(["lz4", "-dc"], stdin=file, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as lz4:
            with tarfile.open(fileobj=lz4.stdout, mode="r|") as tar:
                yield tar

    try:
        with opened() as tar:
            return [{"path": m.name.removeprefix("./"), "dir": m.isdir(), "size": m.size, "time": int(m.mtime * 1000) if 0 < m.mtime < LAST_DATE else 0} for m in tar if m.name != "."]
    except OSError as e:
        raise Wrong(f"It cannot be read: {e.strerror}" if e.errno else DAMAGED) from None
    except (tarfile.TarError, EOFError, zlib.error, lzma.LZMAError, zstd.ZstdError):
        raise Wrong(DAMAGED) from None


def contents(path, secret=""):
    """[{ path, dir, size, time }], and whether files in it need a password"""
    if is_tar(path):
        return tar_contents(path), False
    if not shutil.which("7z"):
        raise Wrong("7-Zip is missing")
    with tempfile.TemporaryDirectory(prefix="muda-") as folder:
        link = Path(folder) / "archive"
        link.symlink_to(Path(path).absolute())
        done = subprocess.run(seven("l", link, "-slt", "-sccUTF-8"), input=f"{secret}\n", capture_output=True, encoding="utf-8", errors="replace", timeout=120, env=in_english())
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
    return {"ok": True, "locked": locked, "items": items[:20000]}


def safe(items, folder):
    """An archive from outside may want to write somewhere else, or fill the disk"""
    for item in items:
        if item["path"].startswith("/") or ".." in item["path"].split("/"):
            raise Wrong("This archive wants to write outside its folder. It was not unpacked.")
    if sum(i["size"] for i in items) > shutil.disk_usage(folder).free * 0.95:
        raise Wrong("There is not enough room on the disk")


def tame(folder):
    """Links that lead out of the folder go away, and everything can be opened and deleted by its owner. Its name must be one that
    nobody can guess: ../NAME/x leads into it now, and after it has moved to a file of the user"""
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
    """Returns how many links were cut"""
    items, locked = contents(file, secret)
    if locked and not secret:
        raise Wrong("It has a password")
    safe(items, made.parent)
    with tempfile.TemporaryDirectory(prefix="muda-") as folder:
        link = Path(folder) / f"archive{hooks.ending(Path(file).name).lower()}"
        link.symlink_to(Path(file).absolute())
        if is_tar(file):
            chosen = ["--", re.sub(r"([*?\[\]\\])", r"\\\1", only)] if only else []
            job.run(["bsdtar", "-x", "--no-same-owner", "-f", str(link), "-C", str(made), *chosen])
        else:
            command = ["7z", "x", "-spd", "-bsp1", "-y", f"-o{made}", "--", str(link), *([only] if only else [])]
            job.run(command, secret=secret, lines=percent(share))
    return tame(made)


def unpack(job, ask):
    secret = ask.get("password", "")

    def work(file, share):
        name = Path(file).name
        stem = name[:len(name) - len(hooks.ending(name))] or name
        target = Path(file).parent
        with Bench(target) as bench:
            made = bench.path / secrets.token_hex(16)
            made.mkdir()
            cut = unpack_into(job, file, made, secret, share)
            inside = list(made.iterdir())
            if not inside:
                raise Wrong("It is empty")
            # One thing in it does not need a folder of its own; a hidden one gets it, or a .zshenv would lie in the home folder unseen
            alone = len(inside) == 1 and not inside[0].name.startswith(".")
            if alone and inside[0].is_symlink():
                raise Wrong("There is only a link in it")
            thing = inside[0].rename(made / secrets.token_hex(16)) if alone else made
            cut += tame(thing) if alone else 0
            if cut:
                job.problems.append("Links that lead out of the folder were left out")
            return place(thing, target, inside[0].name if alone else stem)
    job.each(ask["files"], work, 2)


def one(job, ask):
    """Opens one file out of an archive, as a copy that can only be read"""
    secret = ask.get("password", "")
    memory = Path(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}") / "muda-look"
    disk = hooks.xdg("CACHE") / "muda" / "filetools" / "look"
    for old in (*memory.glob(".muda-*"), *disk.glob(".muda-*")):
        with contextlib.suppress(OSError):
            if old.stat().st_mtime < time.time() - 86400:
                shutil.rmtree(old, ignore_errors=True)
    out_of_a_locked_one = Path(ask["files"][0]).resolve().is_relative_to(memory.resolve())
    place_for_it = memory if secret or out_of_a_locked_one else disk
    place_for_it.mkdir(mode=0o700, parents=True, exist_ok=True)
    with Bench(place_for_it) as bench:
        unpack_into(job, ask["files"][0], bench.path, secret, lambda _share: None, only=ask["item"])
        path = bench.path / ask["item"]
        if not path.is_file():
            raise Wrong("It is not in the archive")
        path.chmod(0o400)
        subprocess.Popen(["gio", "open", str(path)], start_new_session=True)
        job.notice.monitor.kill()
        os._exit(0)


def pack(job, ask):
    files, kind, secret = [Path(f) for f in ask["files"]], ask["format"], ask["password"]
    if len({f.name for f in files}) < len(files):
        raise Wrong("Two of them have the same name")
    name = ask["name"].replace("/", "-")
    with Bench(files[0].parent) as bench:
        out = bench.path / f"out.{kind}"
        job.notice.progress(0, name)
        if kind == "tar.zst":
            if secret:
                raise Wrong("This format has no password")
            places = [w for f in files for w in ("-C", str(f.parent.absolute()), f"./{f.name}")]
            job.run(["bsdtar", "-c", "--zstd", "--options", f"zstd:threads={CORES}", "-f", str(out), *places])
        else:
            command = ["7z", "a", f"-t{kind}", "-spd", "-bsp1", "-y", "-mx=5", "-mmt=on"]
            if kind == "zip" and not re.fullmatch("[ -~]*", secret):
                raise Wrong("A ZIP takes no ñ, ü or é in its password, 7z does")
            if secret:
                command += ["-p", "-mem=AES256" if kind == "zip" else "-mhe=on"]
            job.run([*command, "--", str(out), *(str(f.absolute()) for f in files)], secret=secret,
                    lines=percent(lambda share: job.notice.progress(share, name)))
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

def pages(file):
    done = subprocess.run(["qpdf", "--show-npages", os.path.abspath(file)], capture_output=True, text=True, timeout=20)
    return {"pages": int(done.stdout) if done.stdout.strip().isdigit() else 0}


def facts(ask):
    """Pages of a PDF, length and kind of a film or sound; of the first 30, each one starts a program"""
    def of(file):
        by, tell = (pages, "qpdf") if hooks.ending(file).lower() == ".pdf" else (probe, "ffprobe")
        return {"path": file, **(by(file) if shutil.which(tell) else {})}
    with ThreadPoolExecutor(min(CORES, 8)) as pool:
        return {"ok": True, "items": list(pool.map(of, ask["files"][:30]))}


ANSWERS = {"facts": facts, "preview": preview, "rename": rename, "undo": undo, "look": look, "using": using, "close": close,
           **{f"program-{verb}": answer for verb, answer in programs.ANSWERS.items()}}
WORKS = {"pictures": ("Changing pictures", "image-x-generic", "Pictures are ready", pictures),
         "pdf": ("Working on PDF", "application-pdf", "PDF is ready", pdf),
         "media": ("Converting", "video-x-generic", "Ready", media),
         "unpack": ("Unpacking", "package-x-generic", "Unpacked", unpack),
         "pack": ("Packing", "package-x-generic", "Packed", pack),
         "background": ("Setting the background", "preferences-desktop-wallpaper", "", background_picture),
         "mount": ("Opening the disc image", "media-optical", "The disc image is open", mount),
         "one": ("Opening", "package-x-generic", "", one)}
NOW = {"unpack": ("unpack", {}), "mount": ("mount", {}), "background": ("background", {}), "turn-left": ("pictures", {"turn": 270, "quality": 92}), "turn-right": ("pictures", {"turn": 90, "quality": 92}),
       "pdf-smaller": ("pdf", {"way": "smaller"})}


def main():
    if sys.argv[1:2] == ["now"] and sys.argv[2] in NOW and sys.argv[3:]:
        verb, ask = NOW[sys.argv[2]]
        ask = {**ask, "files": [os.path.abspath(f) for f in sys.argv[3:]]}
    elif len(sys.argv) == 2 and sys.argv[1] in ANSWERS | WORKS:
        verb, ask = sys.argv[1], json.loads(sys.stdin.readline())
    else:
        sys.exit(__doc__)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    try:
        if verb in WORKS:
            background(ask, *WORKS[verb])
        hooks.say(ANSWERS[verb](ask))
    except Wrong as e:
        hooks.say({"ok": False, "error": str(e)})
    except (OSError, subprocess.TimeoutExpired) as e:
        hooks.say({"ok": False, "error": getattr(e, "strerror", None) or "It took too long"})


if __name__ == "__main__":
    main()
