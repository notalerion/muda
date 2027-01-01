#!/usr/bin/python3 -I
"""What Claude Code runs around each step of an agent (.agents-out/hooks.json). Keeps AGENTS.md where words did not.

before a command   one that would hit the desktop of the owner is refused (tools/eye/outside.py), nothing lets it through;
                   one that only waits is refused, with what to do instead. `# why: REASON` in it lets it through
after a change     notes whose file it is, and hands over what the eye (tools/eye/eye) found in that agent's files and what
                   the bus (tools/eye/bus) found when it used what a note of that agent names; new comments in code, once for each file
when it is over    its copy of the tree (tools/tree) goes away if nothing is left in it
at the end         not over while the eye still sees a fault in its files (asks once, and not while something of its own runs in the background)
"""
import glob, json, os, re, subprocess, sys, time

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
sys.dont_write_bytecode = True
import outside

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.realpath(__file__))))
DIR = f"{ROOT}/build/eye"
FULL = 400_000  # words of a conversation after which a fresh agent goes on. Claude Code sums up by itself at 367 000, so this only holds where that is off (docs/goals/pace.md)
LONG = 3  # seconds of pause that nobody may stand and wait for


# what may stand before the program itself
BEFORE = re.compile(r"^(?:(?:do|then|else|if|while|until|!|time|exec|nohup|setsid|nice(?: -n ?\d+)?|env|sudo|bash|sh|command)\s+"
                    r"|timeout\s+(?:-\S+\s+)*\S+\s+|\w+=\S*\s+)+")


def runs(cmd):
    """(the command without the texts in it, the programs it starts with their arguments)"""
    bare = re.sub(r"<<-?\s*['\"]?(\w+)['\"]?(.*?)$.*?^\s*\1$", r"\2", cmd, flags=re.S | re.M)  # not the text of a file
    bare = re.sub(r"(\b(?:(?:ba|z|da)?sh|su)\b[^;&|\n\"']*?\s-\w*c\s+)?(\"(?:\\.|[^\"\\])*\"|'[^']*')", lambda m: m[1] + "\n" + m[2][1:-1] + "\n" if m[1] else "_", bare, flags=re.S)
    bare = re.sub(r"\{[^{}\s]*(?:,|\.\.)[^{}\s]*\}", "_", bare)  # {a,b} is part of a name, not a group of commands
    return bare, [BEFORE.sub("", p.strip(), count=1) for p in re.split(r"[;&|\n(){}`]+", bare)]


def scripts(cmd, programs, cwd):
    """the texts that a command gives to a shell: fed to it, written and started at once, or a file of one's own, outside the tree"""
    shell = r"(?:\S*/)?(?:ba|z|da)?sh\b"
    fed = [m[3] for m in re.finditer(r"(?ms)^([^\n]*)<<-?\s*['\"]?(\w+)['\"]?[^\n]*\n(.*?)^\s*\2$", cmd) if re.search(rf"(^|[;&|(]\s*|\s){shell}(\s+-\w+)*\s*$", m[1])]
    written = {os.path.basename(m[1].strip("\"'")): m[3] for m in re.finditer(r"(?ms)>\s*(\S+)[^\n]*<<-?\s*['\"]?(\w+)['\"]?[^\n]*\n(.*?)^\s*\2$", cmd)}
    written |= {os.path.basename(m[3].strip("\"'")): m[4] for m in re.finditer(r"(?ms)<<-?\s*(['\"]?)(\w+)\1[^\n]*>\s*(\S+)[^\n]*\n(.*?)^\s*\2$", cmd)}
    names = dict(re.findall(r"(?m)(?:^|[;&\s])(\w+)=([^\s;&\"']+)", cmd))
    for p in programs:
        words = re.sub(rf"^{shell}(\s+-\w+)*\s+", "", p).split()
        if not words:
            continue
        at = re.sub(r"\$\{?(\w+)\}?", lambda m: names.get(m[1], os.environ.get(m[1], m[0])), words[0])
        if os.path.basename(at) in written:
            fed.append(written[os.path.basename(at)])
        full = os.path.normpath(os.path.join(cwd, at))
        if not full.startswith(ROOT + "/") and os.path.isfile(full) and os.path.getsize(full) < 100_000:
            with open(full, encoding="utf-8", errors="replace") as f:
                text = f.read()
            if full.endswith(".sh") or re.match(r"#!.*sh\b", text):
                fed.append(text)
    return fed


def endless(program, cwd):
    """a search through build/ and its disk images: 1.1 TB of zeros are one line, which grep takes into memory whole"""
    m = re.match(r"(?:\S*/)?(e?grep|rg)\s+(.*)", program, re.S)
    if not m or re.search(r"--include|--glob|--type|(^|\s)-\w*[gt]\b", m[2]) or m[1] != "rg" and not re.search(r"(^|\s)(-\w*[rR]|--recursive)", m[2]):
        return False
    paths = [w for w in m[2].split() if not w.startswith("-")][1:]  # the first is what is searched
    if m[1] != "rg" and not paths:
        paths = ["."]
    whole = [os.path.normpath(os.path.join(cwd, p)) for p in paths if not re.search(r"\.\w{1,5}$", os.path.basename(p))]
    # rg leaves out what git ignores, unless it is named
    return any(re.match(re.escape(ROOT) + r"/build(/iso[^/]*(/|$)|$)", os.path.realpath(p)) or m[1] != "rg" and p == ROOT for p in whole)


def wide(program, cwd):
    """a search that walks through build/ and upstream/: from the main tree, or from a copy when it follows links"""
    m = re.match(r"(?:\S*/)?(find|e?grep)\s+(.*)", program, re.S)
    if not m or re.search(r"-maxdepth\s+[1-3]\b|-prune\b|--exclude-dir", m[2]):
        return False
    words = m[2].split()
    if m[1] == "find":
        follows = "-L" in words
        start = next((i for i, w in enumerate(words) if w not in ("-L", "-H", "-P")), len(words))
        end = next((i for i, w in enumerate(words[start:], start) if w[0] in "-!"), len(words))
        paths = words[start:end] or ["."]
    else:
        follows = bool(re.search(r"(^|\s)-\w*R|--dereference-recursive", m[2]))
        if not follows and not re.search(r"(^|\s)-\w*r|--recursive", m[2]):
            return False
        paths = [w for w in words if not w.startswith("-") and not re.match(r"\d*>", w)][1:] or ["."]
    trees = re.escape(ROOT) + (r"(/build/trees/[^/]+)?$" if follows else "$")
    return any(re.match(trees, os.path.normpath(os.path.join(cwd, p))) for p in paths)


WALK = ("docs/goals/walk.md: parts 0 and 1 are pressed before their version. What stands there is decided by what it can break: it can lose or delete "
        "files, lock out, stop a start, open a port, say or show a secret. All else goes into part 2, lives for one version and then goes, pressed or not. "
        "One short line under the ### PLACE it belongs to; nothing that a picture or a file can show.")


ONE_LAB = f"{ROOT}/.agents-out/one-lab"


def measuring():
    """who measures right now and needs the computer at rest: its tag stands in .agents-out/measuring. Forgotten there, it ends by itself after 20 minutes"""
    at = f"{ROOT}/.agents-out/measuring"
    try:
        with open(at) as f:
            return f.read().strip() if time.time() - os.stat(at).st_mtime < 1200 else ""
    except OSError:
        return ""


def free_mb():
    with open("/proc/meminfo") as f:
        return next(int(l.split()[1]) // 1024 for l in f if l.startswith("MemAvailable"))


def lane(tag):
    """two lanes for labs (bigboss): one measures, one presses"""
    return "presses" if re.match(r"press|critic|fix", tag) else "measures"


def open_labs():
    """{lab of an agent that stands open now: the tag of its copy}; the eye and the bus serve everybody and do not count"""
    lines = subprocess.run(["pgrep", "-af", r"^timeout --kill-after=5 .*/tools/nested/lab serve [A-Za-z0-9_-]+$"], capture_output=True, text=True).stdout
    found = re.findall(r"(\S*)/tools/nested/lab serve ([\w-]+)$", lines, re.M)
    return {name: m[1] if (m := re.search(r"/build/trees/([a-z]+)", root)) else "" for root, name in found if name not in ("eye", "bus")}


def too_many_labs(cmd, cwd):
    """.agents-out/labs: how many may stand at once, none while the machine stands. Programs of the owner were closed for want of memory, so no reason opens one more"""
    try:
        with open(f"{ROOT}/.agents-out/labs") as f:
            most = int(f.read())
    except (OSError, ValueError):
        return ""
    programs = runs(cmd)[1]
    starts = r"(?:\S*=\S*\s+)*(?:systemd-run\s.*?\s)?(?:nice\s(?:\S+\s+)*?)?\S*nested/lab[\"']?\s+start\s+[\"']?([\w$-]+)"
    names = [m[1] for p in programs if (m := re.match(starts, p))]
    names += [m[1] for text in scripts(cmd, programs, cwd) for m in re.finditer(r"(?m)^[^#\n]*nested/lab[\"']?\s+start\s+[\"']?([\w$-]+)", text)]
    line = f"Your turn comes by itself: `echo YOURTAG >>{ROOT}/.agents-out/turns`, once (YOURTAG! when it takes more than 5 minutes); the shift writes to you. Ask nobody. Until then write your scripts and read."
    stand = open_labs()
    if all(n in stand for n in names):
        return ""
    mine = lane(m[1] if (m := re.search(r"/build/trees/([a-z]+)", cwd)) else "")
    beside = [name for name, tag in stand.items() if lane(tag) == mine]
    if os.path.exists(ONE_LAB) and (stand or not os.path.exists(f"{ROOT}/.agents-out/beside")):
        return f"The machine has the memory: one lab at most beside it. {line}"
    if beside or len(stand) >= most or free_mb() < 8000:
        return (f"One lab that measures and one that presses stand at a time (bigboss), over 8 GB free: {', '.join(stand) or 'none'} now, {free_mb() / 1000:.1f} GB. {line} "
                "Close yours with `tools/nested/lab stop NAME` as soon as it has nothing to do.")
    return ""


def refusal(cmd, later, cwd=ROOT):
    if why := too_many_labs(cmd, cwd):
        return why
    if "# why:" in cmd:
        return ""
    bare, programs = runs(cmd)
    home = cwd
    heavy = far = False
    for p in programs:
        heavy = heavy or endless(p, cwd)
        far = far or wide(p, cwd)
        if m := re.match(r"cd\s+(\S+)(?:\s+\d?>\S+)?$", p):
            cwd = os.path.join(cwd, m[1])
    if heavy:  # in the background too: it once took 20 GB and the desktop with it
        return ("A search through build/ reads disk images of 1.1 TB as one line and fills the memory. Name the log file, or the kind: "
                "`grep -r --include='*.log' WORD build/eye`, `rg -g '*.txt' WORD build/iso-disks`.")
    if "command ls" not in bare and any(re.match(r"ls\s+(?:-\S+\s+)*-(?!-)\w*t(?!=)", p) and "--time" not in p for p in programs):
        return "`ls` is eza here and its -t wants a field, so this fails and gives nothing: `command ls -t FOLDER`."
    boots = r"\S*os/iso/vm\s+(start|from)\b|\S*os/iso/walk\b|qemu-system-\w+\s|docker\s+run\b[^;\n]*(muda-iso-vm|qemu-system)"
    if not re.match(re.escape(ROOT) + r"/build/trees/better(-\d+)?(/|$)", home) and (
            any(re.match(boots, p) for p in programs) or any(re.search(r"(?m)^[^#\n]*iso/vm[\"']?\s+(start|from)\b", text) for text in scripts(cmd, programs, cwd))):
        return ("There is one place for a virtual machine, and the next version has it. Ask first: `hcom send @better- --intent request -- 'machine for TICKET: what, GB, minutes'` "
                "and go on with another point. What can wait goes as an [M] line into docs/goals/walk.md, it is pressed in the next run. With the yes: `# why: better said yes`.")
    opens = r"\S*tools/nested/lab\s+start\b"
    if (who := measuring()) and not re.match(re.escape(ROOT) + rf"/build/trees/{re.escape(who)}(-\d+)?(/|$)", home) and (
            any(re.match(rf"(?:systemd-run\s.*?\s)?(?:nice\s(?:\S+\s+)*?)?(?:{opens}|\S*tools/build/build\.sh\b|cmake\s+--build\b|ninja\b|cargo\s+build\b)", p) for p in programs) or
            any(re.search(r"(?m)^[^#\n]*(nested/lab[\"']?\s+start\b|cmake\s+--build\b)", text) for text in scripts(cmd, programs, cwd))):
        return f"@{who}- measures for some minutes and needs the computer at rest: no lab and no build until then. Go on with reading and changing, try this again in five minutes."
    if later:
        return ""
    if far:
        return ("This search walks through build/ and upstream/ too, up to two minutes; `-not -path` hides them, it still goes in. "
                "Name the folders: `grep -rn WORD shell prototype modules hypr os tools docs`, `find shell prototype -name ...`.")

    def starts(what):
        return any(re.match(what, p) for p in programs)

    if starts(r"\S*tools/build/build\.sh|\S*one-build\b|\S*os/iso/build\b|\S*plugins/\S+/build\.sh\b|cargo (build|test)\b|ninja\b|makepkg\b"):
        return "Building takes minutes. Send it with run_in_background: true and do the next point; you are called when it ends."
    if re.search(r"\b(while|until)\b[^\n]*?\bdo\b.*?\bsleep\b.*?\bdone\b", bare, re.S):
        return ("A loop that looks whether something has ended. Send it with run_in_background: true and do the next point, "
                "or `tools/nested/bin/until-ok SECONDS CMD` for something that comes within a few seconds.")
    pause = sum(float(n) * {"m": 60}.get(u, 1) for p in programs for n, u in re.findall(r"^(?:sleep|hcom listen)\s+(\d*\.?\d+)([sm]?)\b", p))
    if pause >= LONG:
        return (f"{pause:.0f} s of fixed pause. In the sandbox: `drawn` (all stands still) or `until-ok SECONDS CMD`, "
                "they go on at the right moment. For something long: run_in_background: true. A message wakes you by itself: end your turn.")
    if re.search(r"\btail\b[^;\n]*-f\s+/dev/null", re.sub(r"read\s+-t\s*[012]\s*<\s*<\([^)]*\)", "", bare)) and not re.search(r"\bdocker\s+run\s[^;\n]*-\w*d\b", bare):
        return ("`tail -f /dev/null` is a pause by another name. Send the whole walk with run_in_background: true, pauses, pictures and all, "
                "and look at one sheet at its end; meanwhile the next point.")
    if starts(r"\S*os/iso/vm\s+(save|installer)\b|\S*os/test/[\w-]+\.sh\b") or any(float(n) > 8 for p in programs for n in re.findall(r"^\S*until-ok\s+(\d+)", p)):
        return ("Too long to stand and look at. Send it with run_in_background: true, together with all that comes after it (the picture, the log): "
                "you are called when it ends, meanwhile the next point.")
    if any(re.fullmatch(r"ls(\s+-\S+)*", p) for p in programs):
        return "A bare `ls` waits here for input until the time is up: name the folder, `ls .`"
    if starts(r"git\s+(-C\s+\S+\s+)?(clone|fetch)\b[^;\n]*https?:|pip\s+download\b") or re.search(r"\b(curl|wget)\b[^;\n|]*(/archive/|codeload|\.tar\.|\.zip\b)", cmd):
        return ("The line here gives 0.1 to 0.3 MB/s: this is two minutes of standing. Look in build/sources first (Hyprland and what others fetched), "
                "else send it with run_in_background: true into build/sources/NAME-VERSION, for all, and do the next point.")
    presses = re.match(re.escape(ROOT) + r"/build/trees/press(files|desk)?(-\d+)?(/|$)", home)
    if starts(r"\S*tools/nested/lab\s+start\b") and not presses:
        return ("No lab of your own (AGENTS.md, rule 1): the eye loads what you save, @think- reads it. " + WALK + " Give, and do the next point. Only if the cause cannot be read out of the code, or a repair "
                "of this fault has failed before: one run of at most 2 minutes, with `# why: REASON`.")
    if starts(r"find\s+/(\s|$)"):
        return "`find /` goes through every disk for minutes. Name the folder: this tree, /usr/share, /usr/lib/qt6 ..."
    if starts(r"\S*tools/nested/session\b"):
        return ("A whole desktop for one question. The eye already loads every saved file in the three styles: read "
                "build/eye/{windows,nothing,default}.png and just go on, faults come to you. To click yourself: "
                "`tools/nested/lab start YOURNAME --dots`, then `lab do YOURNAME CMD`, `lab reload YOURNAME`.")
    return ""


PARTS = ("shell", "prototype", "modules", "plugins", "os", "login", "hypr")


def no_origin(path, text):
    """of some size, or a picture, and not a word where it comes from"""
    if not re.search(rf"(^|/)({'|'.join(PARTS)})/.*\.(qml|py|js|rs|cpp|lua|sh|svg)$", path):
        return False
    return (path.endswith(".svg") or text.count("\n") >= 120) \
        and not re.search(r"^\W*(From|New): \S.{15,}", "\n".join(text.split("\n")[:25]), re.M)


def made(top, since):
    """such files that came into the tree since then, however they were written"""
    r = subprocess.run(["git", "-C", top, "ls-files", "-o", "--exclude-standard", "--", *PARTS], capture_output=True, text=True, timeout=3)
    for p in r.stdout.splitlines():
        try:
            if os.path.getmtime(f"{top}/{p}") >= since:
                with open(f"{top}/{p}", encoding="utf-8", errors="replace") as f:
                    if no_origin(p, f.read()):
                        yield p
        except OSError:
            pass


def from_nothing(given):
    if os.path.exists(given.get("file_path", "")) or not no_origin(given.get("file_path", ""), given.get("content", "")):
        return ""
    return ("A new file of this size, and no word where it comes from. First look for finished work: this tree (docs/PIECES.md, "
            "grep), upstream/, then GitHub (`gh search repos`, `gh search code`). Take it and adapt it. Then one line at the top: "
            "`From: URL or path, what was taken`, or `New: what you looked at and why nothing fits`.")


QUOTED = r'"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\''
SLASHES = r"(?P<note>//[^\n]*|/\*.*?\*/)"
JS_REGEX = r"(?:(?<=[(,=:\[!&|?{;])|(?<=[(,=:\[!&|?{;] )|(?<=return ))/(?![*/])(?:\\.|\[(?:\\.|[^\]\\\n])*\]|[^/\\\[\n])+/"
SCRIPT = rf"{JS_REGEX}|{SLASHES}|{QUOTED}|`(?:\\.|[^`\\])*`"
CPP = rf'R"(\w*)\(.*?\)\1"|{SLASHES}|{QUOTED}'
LANGUAGES = {ending: re.compile(rule, re.S | re.M) for ending, rule in {
    "qml": SCRIPT, "js": SCRIPT, "cpp": CPP, "hpp": CPP,
    "rs": rf'\bb?r(#*)".*?"\1|{SLASHES}|"(?:\\.|[^"\\])*"|\'(?:\\[^\n]+?|[^\'\\\n])\'',
    "py": rf'""".*?"""|\'\'\'.*?\'\'\'|(?P<note>#[^\n]*)|{QUOTED}',
    "sh": r'<<-?\s*(["\']?)(\w+)\1.*?^\s*\2$|\\.|(?<![^\s;(|&])(?P<note>#[^\n]*)|"(?:\\.|[^"\\])*"|\'[^\']*\'',
    "lua": rf"(?P<note>--\[\[.*?\]\]|--[^\n]*)|\[\[.*?\]\]|{QUOTED}",
}.items()}
KEPT = re.compile(r"https?://|SPDX|[Cc]opyright|\b(?:From|New): |why:|qmllint|qmlformat|shellcheck|clang-format|clang-tidy|NOLINT|noqa|"
                  r"type: ignore|pylint|luacheck|SAFETY:|^#!|^//@|^// namespace\b|^/\*\w+\*/$")
INTERFACE = re.compile(r"\.rs$|(^|/)services/[^/]+$|^modules/[^/]+/[^/]+$")
PUBLIC = {"rs": re.compile(r"\s*(?:#\[.*\]\s*)?pub\b"),
          "qml": re.compile(r" {0,4}(?:(?:readonly|required|default) )*(?:property \S+|function|signal) (?!_)")}


def unkept_comments(path, text):
    ending = path.rpartition(".")[2]
    if ending not in LANGUAGES:
        return []
    lines = text.split("\n")
    notes = [(text.count("\n", 0, m.start("note")) + 1, m["note"]) for m in LANGUAGES[ending].finditer(text) if m["note"]]
    alone = {at + n for at, note in notes for n, part in enumerate(note.split("\n")) if lines[at + n - 1].strip() == part.strip()}
    code = [n for n, line in enumerate(lines, 1) if line.strip() and n not in alone]
    head_ends = next((n for n in code if not re.match(r"\.?pragma ", lines[n - 1])), len(lines) + 1)

    def is_contract(at):
        about = next((n for n in code if n >= at), None)
        return about and ending in PUBLIC and INTERFACE.search(path) and PUBLIC[ending].match(lines[about - 1])

    return [(at, note) for at, note in notes
            if at >= head_ends and re.search(r"\w", note) and not KEPT.search(note) and not is_contract(at)]


def changes(diff):
    """({file: numbers of its added lines}, all removed lines)"""
    added, removed, path = {}, set(), ""
    for line in diff.split("\n"):
        if line.startswith("+++ "):
            path = line[6:].rstrip("\t")
        elif line.startswith("-") and not line.startswith("--- "):
            removed.add(line[1:].strip())
        elif m := re.match(r"@@ -\S+ \+(\d+)(?:,(\d+))? @@", line):
            added.setdefault(path, set()).update(range(int(m[1]), int(m[1]) + int(m[2] or 1)))
    return added, removed


def added_comments(path, text, added, removed):
    before = "\n".join(removed)
    return [(at, note) for at, note in unkept_comments(path, text)
            if added.intersection(range(at, at + note.count("\n") + 1)) and note.split("\n")[0] not in before]


NOT_IN_QT = re.compile(r"\b(?:flatMap|findLast(?:Index)?|fromEntries|matchAll|structuredClone|toSorted|toReversed|toSpliced)\(|\.at\(-|[\])]\.flat\(|\.replaceAll\([^)]")


def not_in_qt(path, text, added):
    """names of JavaScript that Qt's own does not have: the file loads, and falls when the line runs"""
    if not path.endswith((".qml", ".js")) or re.search(r"(^|/)tests/", path):
        return []
    return [(n, line.strip()) for n, line in enumerate(text.split("\n"), 1) if n in added and NOT_IN_QT.search(line)]


def not_loading(top, paths):
    """what tools/qml-check says of these files"""
    paths = [p for p in paths if p.endswith(".qml")]
    try:
        return subprocess.run([f"{ROOT}/tools/qml-check", top, *paths], capture_output=True, text=True, timeout=3).stdout.splitlines() if paths else []
    except (OSError, subprocess.TimeoutExpired):
        return []


def since_trunk(top, paths):
    """(file, its text, numbers of its new lines, all removed lines)"""
    def git(*args, at=top):
        return subprocess.run(["git", "-C", at, *args], capture_output=True, encoding="utf-8", errors="replace", timeout=2).stdout

    paths = [p for p in paths if p.rpartition(".")[2] in LANGUAGES]
    if not paths:
        return
    base = git("merge-base", "HEAD", git("rev-parse", "HEAD", at=ROOT).strip()).strip()
    added, removed = changes(git("diff", "--no-ext-diff", "-U0", "-M", base))
    untracked = git("ls-files", "-o", "--exclude-standard", "--", *paths).splitlines()
    for p in paths:
        if p in added or p in untracked:
            with open(f"{top}/{p}", encoding="utf-8", errors="replace") as f:
                text = f.read()
            yield p, text, set(range(1, text.count("\n") + 2)) if p in untracked else added[p], removed


def load(path, other):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return other


def size(path):
    """how long the conversation is by now, from its last lines"""
    try:
        with open(path, "rb") as f:
            f.seek(0, 2)
            f.seek(max(0, f.tell() - 400_000))
            lines = f.read().split(b"\n")
    except OSError:
        return 0
    for l in reversed(lines):
        if b'"cache_read_input_tokens"' in l:
            try:
                u = json.loads(l)["message"]["usage"]
                return sum(u.get(k, 0) for k in ("input_tokens", "cache_read_input_tokens", "cache_creation_input_tokens"))
            except (ValueError, KeyError, TypeError):
                pass
    return 0


def waits(path):
    """whether something that this agent sent into the background still runs: its end wakes it, so it may stop until then"""
    try:
        with open(path, "rb") as f:
            f.seek(0, 2)
            f.seek(max(0, f.tell() - 4_000_000))
            text = f.read().decode(errors="replace")
    except OSError:
        return False
    return bool(set(re.findall(r"running in background with ID: (\w{6,})", text))
                - set(re.findall(r"(?:<task-id>|stopped task:? )(\w+)", text)))


def copy_of(path):
    """(name of the copy or "", folder of that tree)"""
    m = re.match(re.escape(ROOT) + r"/build/trees/([\w-]+)(?=/|$)", path)
    return (m[1], m[0]) if m else ("", ROOT)


def answers(session, text):
    """what the bus found, said once: whoever takes the file away says it. Of an agent that is gone: to who opens its ticket"""
    whose = [re.sub(r"\W", "", session or "") or "-"] + ["ticket-" + t for t in re.findall(r"docs/(?:goals|tasks|fixes)/(\d[\w-]+)\.md", text)]
    for p in sorted(p for w in whose for p in glob.glob(f"{DIR}/stop/{w}.*.answer")):
        try:
            os.rename(p, p + ".said")
            with open(p + ".said", encoding="utf-8") as f:
                yield f.read()
            os.remove(p + ".said")
        except OSError:
            pass


LISTS_OF_ALL = {f"docs/goals/{n}.md" for n in ("queue", "next", "walk", "version-2", "pace")}


def goals(files, top):
    """rules still open in the pages of goals that this agent works on; a line `Waits: FOR WHOM OR WHAT` in the page lets it stop"""
    for p in files:
        if p not in LISTS_OF_ALL and re.fullmatch(r"docs/goals/[\w-]+\.md", p):
            with open(f"{top}/{p}", encoding="utf-8") as f:
                text = f.read()
            n = len(re.findall(r"^- \[ \] ", text, re.M))
            if n and not re.search(r"^Waits: \S.{9,}", text, re.M):
                yield f"{p}: {n} rules open"


def fetched(p, top, began):
    """it is new on the disk because the work of others came in: as committed, and that before this step"""
    git = lambda *a: subprocess.run(["git", "-C", top, *a, "--", p], capture_output=True, text=True).stdout.strip()
    return not git("status", "--porcelain") and int(git("log", "-1", "--format=%ct") or began) < int(began)


def touched(tool, given, cwd, top, began):
    """the files of the tree that this step has written"""
    if tool in ("Edit", "Write"):
        paths = [given.get("file_path", "")]
    else:
        paths = re.findall(r"[\w./-]+\.(?:qml|js|py|lua|md|cpp|hpp|rs|sh)\b", given.get("command", ""))
    for p in paths:
        p = os.path.realpath(os.path.join(cwd, p))
        if p.startswith(top + "/") and os.path.isfile(p) and os.path.getmtime(p) >= began and (tool in ("Edit", "Write") or not fetched(p, top, began)):
            yield os.path.relpath(p, top)


def main():
    d = json.load(sys.stdin)
    who = re.sub(r"\W", "", d.get("agent_id") or d.get("session_id") or "x")
    event, given = d.get("hook_event_name"), d.get("tool_input") or {}
    own = f"{DIR}/who/{who}.json"
    cwd = os.path.realpath(d.get("cwd") or ROOT)
    tree, top = copy_of(cwd)
    step = f"{DIR}/who/{re.sub(r'[^0-9A-Za-z]', '', d.get('tool_use_id') or 'x')}.step"  # its age is when the step began

    def say(**more):
        print(json.dumps({"hookSpecificOutput": {"hookEventName": event, **more}}))

    if event == "PreToolUse":
        why = from_nothing(given) if d.get("tool_name") == "Write" else \
            outside.refusal(given.get("command", ""), cwd) or \
            refusal(given.get("command", ""), given.get("run_in_background") or d.get("tool_name") == "Monitor", cwd)
        if why:
            with open(f"{DIR}/refused.log", "a", encoding="utf-8") as f:
                f.write(f"{time.strftime('%H:%M:%S')} {who[:8]} {why[:40]} | {(given.get('command') or given.get('file_path', ''))[:600]!r}\n")
            say(permissionDecision="deny", permissionDecisionReason=why)
        elif not given.get("run_in_background"):
            open(step, "w").close()
        return
    if event == "SessionEnd":
        if tree and d.get("reason") not in ("clear", "resume"):
            r = subprocess.run([f"{ROOT}/tools/tree", "end", tree], cwd=ROOT, capture_output=True, text=True)
            with open(f"{DIR}/trees.log", "a", encoding="utf-8") as f:
                f.write(f"{time.strftime('%H:%M:%S')} {tree} {'gone' if not r.returncode else r.stderr.strip()}\n")
        return

    mine = load(own, {"files": [], "told": []})
    written = sorted(set(touched(d.get("tool_name"), given, cwd, top, os.path.getmtime(step) if os.path.exists(step) else time.time() - 90))) if event == "PostToolUse" else []
    mine["files"] = sorted(set(mine["files"]) | set(written))
    began, notes = 0, []
    if event == "PostToolUse" and os.path.exists(step):
        began = os.path.getmtime(step)
        os.remove(step)
        new = [p for p in made(top, began) if p not in mine.setdefault("origin", [])]
        if new:
            mine["origin"] += new
            notes.append("New, and not a word where it comes from: " + ", ".join(new[:6]) + ". Look for finished work (docs/PIECES.md, "
                         "upstream/, GitHub), take it, and write at the top `From: URL or path, what was taken` or `New: what you "
                         "looked at and why nothing fits`. A picture is fetched, never drawn (AGENTS.md).")
        if time.time() - began > 20:
            notes.append(f"You stood {time.time() - began:.0f} s in front of that command. What takes longer than a few seconds goes "
                         "with run_in_background: true, and you do the next point meanwhile.")
    if "docs/goals/walk.md" in written and not mine.get("walk"):
        mine["walk"] = True
        notes.append(WALK)
    broken = [l for l in not_loading(top, written) if re.sub(r":\d+: ", " ", l) not in mine.setdefault("not_loading", [])]
    if broken:
        mine["not_loading"] += [re.sub(r":\d+: ", " ", l) for l in broken]
        notes.append("This does not load, and tools/tree give will not take it:\n" + "\n".join(broken[:6]))
    for p, text, added, removed in since_trunk(top, written):
        missing = [(at, line) for at, line in not_in_qt(p, text, added) if f"{p} {line}" not in mine.setdefault("not_in_qt", [])]
        if missing:
            mine["not_in_qt"] += [f"{p} {line}" for _, line in missing]
            notes.append(f"Qt's JavaScript does not have this, {p} loads and falls when the line runs. Instead: [].concat(...list.map(f)), "
                         "v[v.length - 1], reduce, slice().sort(), split().join():\n" + "\n".join(f"{at}: {line[:120]}" for at, line in missing[:5]))
        found = [] if p in mine.setdefault("commented", []) else added_comments(p, text, added, removed)
        if not found:
            continue
        mine["commented"].append(p)
        with open(f"{DIR}/comments.log", "a", encoding="utf-8") as f:
            f.write(f"{time.strftime('%H:%M:%S')} {who[:8]} {tree} {p} {len(found)}\n")
        notes.append(f"New comments in {p}: {len(found)}. Our code has none (docs/CODE.md): let a name, a type or a small function say it, "
                     "or delete the line. What a foreign program forces on us stays, with its link. Said once for this file:\n"
                     + "\n".join(f"{at}: {note.splitlines()[0][:100]}" for at, note in found[:5]))
    faults = [f for f in load(f"{DIR}/faults.json", []) if (tree in f["makers"] if f.get("makers") else f["file"] in mine["files"])
              and f.get("tree", "") in ("", tree)]
    new = [f for f in faults if f["id"] not in mine["told"]]
    text = "\n".join(f"{f['file']}:{f['line']} {f['text']} ({f['style']}{', main branch at ' + f['commit'] if f.get('commit') else ''})" for f in (new or faults)[:8])
    used = list(answers(d.get("session_id"), given.get("command") or given.get("file_path") or "")) if event in ("PostToolUse", "Stop") else []
    if used:
        used = ["The bus tried what you left a note for, twice, and it is wrong. Repair it, then leave the note again:\n" + "\n".join(used)]
    if event == "Stop":
        open_ = [] if mine.get("full") else list(goals(mine["files"], top))  # who hands over may stop
        if used or (faults or open_) and not d.get("stop_hook_active") and not waits(d.get("transcript_path", "")):
            print(json.dumps({"decision": "block", "reason": "\n".join(
                ["Not finished. If an order or "
                 "somebody else holds up all that is left: a line `Waits: FOR WHOM OR WHAT` in the ticket; take it out when you go on."]
                + used + open_ + (["The eye still sees faults in your files:\n" + text] if faults else []))}))
        return
    long = not mine.get("full") and size(d.get("transcript_path", "")) > FULL
    if long:
        mine["full"] = True
    mine["told"] = (mine["told"] + [f["id"] for f in new])[-200:]
    with open(own + ".new", "w", encoding="utf-8") as f:
        json.dump(mine, f)
    os.replace(own + ".new", own)
    notes += used
    if new:
        notes.append("The eye found in files you changed, or after a commit of yours (repair it when your present point is done):\n" + text)
    if long:
        notes.append("Your conversation is long now, a fresh agent goes on faster. Finish the present point, commit, write into "
                     "your ticket what is done, what is next and what was tried in vain (under 25 lines), tell whoever leads "
                     "you 'relief: TICKET' and stop.")
    if notes:
        say(additionalContext="\n\n".join(notes))


if __name__ == "__main__":
    os.makedirs(f"{DIR}/who", exist_ok=True)
    try:
        main()
    except Exception as e:  # a fault here must never stop an agent
        print(f"eye hook: {e}", file=sys.stderr)
