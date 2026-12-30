#!/usr/bin/python3 -I
"""What Claude Code runs around each step of an agent (.agents-out/hooks.json). Keeps docs/FOCUS.md where words did not.

before a command   one that only waits is refused, with what to do instead. `# why: REASON` in it lets it through
after a change     notes whose file it is, and hands over what the eye (tools/eye/eye) found in that agent's files
when it is over    its copy of the tree (tools/tree) goes away if nothing is left in it
at the end         not over while the eye still sees a fault in its files (asks once)
"""
import json, os, re, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.realpath(__file__))))
DIR = f"{ROOT}/build/eye"
FULL = 200_000  # words of a conversation after which an agent forgets its aim and slows down: a fresh one goes on
LONG = 3  # seconds of pause that nobody may stand and wait for


# what may stand before the program itself
BEFORE = re.compile(r"^(?:(?:do|then|else|if|while|until|!|time|exec|nohup|setsid|nice(?: -n ?\d+)?|env|sudo|bash|sh|command)\s+"
                    r"|timeout\s+(?:-\S+\s+)*\S+\s+|\w+=\S*\s+|\S*tools/nested/mine\s+\S+\s+)+")


def runs(cmd):
    """(the command without the texts in it, the programs it starts with their arguments)"""
    bare = re.sub(r"<<-?\s*['\"]?(\w+)['\"]?(.*?)$.*?^\s*\1$", r"\2", cmd, flags=re.S | re.M)  # not the text of a file
    bare = re.sub(r"(-\w*c\s+)?(\"(?:\\.|[^\"\\])*\"|'[^']*')", lambda m: m[1] + "\n" + m[2][1:-1] + "\n" if m[1] else "_", bare, flags=re.S)
    return bare, [BEFORE.sub("", p.strip(), count=1) for p in re.split(r"[;&|\n(){}`]+", bare)]


def refusal(cmd, later):
    if later or "# why:" in cmd:
        return ""
    bare, programs = runs(cmd)

    def starts(what):
        return any(re.match(what, p) for p in programs)

    if starts(r"\S*tools/build/build\.sh|\S*one-build\b|\S*os/iso/build\b|cargo (build|test)\b|ninja\b|makepkg\b"):
        return "Building takes minutes. Send it with run_in_background: true and do the next point; you are called when it ends."
    if re.search(r"\b(while|until)\b[^\n]*?\bdo\b.*?\bsleep\b.*?\bdone\b", bare, re.S):
        return ("A loop that looks whether something has ended. Send it with run_in_background: true and do the next point, "
                "or `tools/nested/bin/until-ok SECONDS CMD` for something that comes within a few seconds.")
    pause = sum(float(n) * {"m": 60}.get(u, 1) for p in programs for n, u in re.findall(r"^(?:sleep|hcom listen)\s+(\d*\.?\d+)([sm]?)\b", p))
    if pause >= LONG:
        return (f"{pause:.0f} s of fixed pause. In the sandbox: `drawn` (all stands still) or `until-ok SECONDS CMD`, "
                "they go on at the right moment. For something long: run_in_background: true. A message wakes you by itself: end your turn.")
    if any(re.fullmatch(r"ls(\s+-\S+)*", p) for p in programs):
        return "A bare `ls` waits here for input until the time is up: name the folder, `ls .`"
    if starts(r"find\s+/(\s|$)"):
        return "`find /` goes through every disk for minutes. Name the folder: this tree, /usr/share, /usr/lib/qt6 ..."
    if starts(r"\S*tools/nested/(session|try|look)\b"):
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


def copy_of(path):
    """(name of the copy or "", folder of that tree)"""
    m = re.match(re.escape(ROOT) + r"/build/trees/([\w-]+)(?=/|$)", path)
    return (m[1], m[0]) if m else ("", ROOT)


def goals(files, top):
    """rules still open in the pages of goals that this agent works on"""
    for p in files:
        if re.fullmatch(r"docs/goals/[\w-]+\.md", p):
            with open(f"{top}/{p}", encoding="utf-8") as f:
                n = len(re.findall(r"^- \[ \] ", f.read(), re.M))
            if n:
                yield f"{p}: {n} rules open"


def touched(tool, given, cwd, top):
    """the files of the tree that this step has just written"""
    if tool in ("Edit", "Write"):
        paths = [given.get("file_path", "")]
    else:
        paths = re.findall(r"[\w./-]+\.(?:qml|js|py|lua|md)\b", given.get("command", ""))
    for p in paths:
        p = os.path.realpath(os.path.join(cwd, p))
        if p.startswith(top + "/") and os.path.isfile(p) and time.time() - os.path.getmtime(p) < 90:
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
            refusal(given.get("command", ""), given.get("run_in_background"))
        if why:
            with open(f"{DIR}/refused.log", "a", encoding="utf-8") as f:
                f.write(f"{time.strftime('%H:%M:%S')} {who[:8]} {why[:40]} | {(given.get('command') or given.get('file_path', ''))[:600]!r}\n")
            say(permissionDecision="deny", permissionDecisionReason=why)
        elif not given.get("run_in_background"):
            open(step, "w").close()
        return
    if event in ("SessionStart", "SubagentStart"):
        with open(f"{ROOT}/docs/FOCUS.md", encoding="utf-8") as f:
            say(additionalContext=f.read())
        return

    if event == "SessionEnd":
        if tree and d.get("reason") not in ("clear", "resume"):
            r = subprocess.run([f"{ROOT}/tools/tree", "end", tree], cwd=ROOT, capture_output=True, text=True)
            with open(f"{DIR}/trees.log", "a", encoding="utf-8") as f:
                f.write(f"{time.strftime('%H:%M:%S')} {tree} {'gone' if not r.returncode else r.stderr.strip()}\n")
        return

    mine = load(own, {"files": [], "told": []})
    if event == "PostToolUse":
        mine["files"] = sorted(set(mine["files"]) | set(touched(d.get("tool_name"), given, cwd, top)))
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
        if time.time() - began > 20 and not mine.get("slow"):
            mine["slow"] = True
            notes.append(f"You stood {time.time() - began:.0f} s in front of that command. What takes longer than a few seconds goes "
                         "with run_in_background: true, and you do the next point meanwhile. (Said once.)")
    faults = [f for f in load(f"{DIR}/faults.json", []) if f["file"] in mine["files"]
              and f.get("tree", "") in ("", tree)]
    new = [f for f in faults if f["id"] not in mine["told"]]
    text = "\n".join(f"{f['file']}:{f['line']} {f['text']} ({f['style']})" for f in (new or faults)[:8])
    if event == "Stop":
        open_ = [] if mine.get("full") else list(goals(mine["files"], top))  # who hands over may stop
        if (faults or open_) and not d.get("stop_hook_active"):
            print(json.dumps({"decision": "block", "reason": "\n".join(
                ["Not finished. If you only wait for something of yours that runs in the background, say so and stop."]
                + open_ + (["The eye still sees faults in your files:\n" + text] if faults else []))}))
        return
    long = not mine.get("full") and size(d.get("transcript_path", "")) > FULL
    if long:
        mine["full"] = True
    mine["told"] = (mine["told"] + [f["id"] for f in new])[-200:]
    with open(own + ".new", "w", encoding="utf-8") as f:
        json.dump(mine, f)
    os.replace(own + ".new", own)
    if new:
        notes.append("The eye found in files you changed (repair it when your present point is done):\n" + text)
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
