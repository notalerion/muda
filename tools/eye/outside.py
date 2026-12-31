#!/usr/bin/python3 -I
"""The desktop of the owner is no place to try things: refuses a command that would end it or touch its settings, also when
the harm is in a script file that the command starts, or in one that this script starts or sources.

tools/eye/hook.py asks it before each command of a Claude agent; `# why:` opens nothing here.
.agents/hooks.json asks it before each command of an agy agent.
tools/eye/outside.py COMMAND    says what it would answer

Not seen: programs that are compiled, what Python does without starting a program, names put together while running.

New: tools/nested/guard.sh protects a script that sources it, this one covers those that forgot; bashlex and shellcheck are not on
every computer and do not follow a script into the next.
"""
import collections, json, os, re, sys

HOME = os.path.expanduser("~")
DESKTOP = ("qs", "quickshell", "Hyprland", "qs -p /muda/shell", "/usr/bin/Hyprland", "/usr/bin/qs -p /muda/shell")
NAMED = re.compile(r"(?<![\w/.-])(qs|quickshell|hyprland)(?![\w.-])", re.I)
SHELLS = {"bash", "sh", "zsh", "dash"}
SOURCES = {"source", "."}
KILLS = {"pkill", "killall"}
WRITES = {"rm", "mv", "cp", "ln", "install", "rsync", "tee", "truncate", "shred", "unlink", "rmdir"}
ALL_ARGUMENTS = WRITES - {"cp", "ln", "install", "rsync"}
WRAPPERS = {"env", "nohup", "setsid", "exec", "command", "builtin", "sudo", "nice", "ionice", "stdbuf", "timeout", "systemd-run",
            "xargs", "until-ok", "flock", "time", "chrt", "taskset", "watch", "strace"}
KEYWORDS = {"do", "then", "else", "elif", "if", "while", "until", "!", "time", "{", "}"}
SETS = {"export", "local", "declare", "readonly", "typeset"}
MACHINES = {"docker", "podman", "bwrap", "vm", "session", "try", "look", "quiet"}
INSIDE = {"fresh", "serve"}
INSTALLS = {"install", "update", "uninstall", "rollback", "rebuild", "session", "first-start", "finish", "login"}
VALUED = {"-u", "-p", "-k", "-s", "-o", "-E", "-c", "-I", "-P", "-L", "--unit", "--setenv", "--property"}
STOPS = {"stop", "restart", "try-restart", "reload-or-restart", "kill", "isolate", "exit"}
DEEP = 3
UNKNOWN = "\x03"
QUOTED_DOLLAR, QUOTED_TILDE = "\x01", "\x02"

GUARD = re.compile(r"""\[\[?\s*"?\$\{?MUDA_NESTED(?::?-[^}]*)?\}?"?\s*==?\s*"?1"?\s*\]\]?\s*\|\|\s*(?:\{[^}\n]*?)?\b(?:exit|return)\b
    |\[\[?\s*"?\$\{?MUDA_NESTED(?::?-[^}]*)?\}?"?\s*!=\s*"?1"?\s*\]\]?\s*(?:&&\s*(?:\{[^}\n]*?)?|;\s*then\s[^\n]*?|\n?\s*then\s+[^\n]*?)\b(?:exit|return)\b
    |^\s*(?:source|\.)\s+\S*tools/nested/guard\.sh|^\s*(?:source|\.)\s+"?\$\S*/guard\.sh
    |MUDA_NESTED[^\n]*(?:\n\s+)?[^\n]*(?:sys\.exit|SystemExit)""", re.X | re.M)
CALLS = r"(?:subprocess\.\w+|os\.system|os\.popen|os\.exec\w+|Popen|\brun|\bsh)\s*\([^\n]{0,60}?"
IN_PYTHON = re.compile(CALLS + r"\b(?:(?:pkill|killall)\b[^\n]{0,60}?\b(?:qs|quickshell|Hyprland)\b|hyprctl\W+(?:reload|dispatch\W+exit)"
                       r"|systemctl\W+--user\W+(?:stop|restart)\b)")

Command = collections.namedtuple("Command", "words targets stdin")


def closing(text, i, opened, closed):
    """where the bracket that opens before i ends, quotes left alone"""
    depth, quote = 1, ""
    while i < len(text):
        c = text[i]
        if c == "\\" and quote != "'":
            i += 1
        elif quote:
            quote = "" if c == quote else quote
        elif c in "'\"":
            quote = c
        elif c == opened:
            depth += 1
        elif c == closed:
            depth -= 1
            if not depth:
                return i
        i += 1
    return len(text)


def commands(text):
    """the simple commands of a shell text in their order, those in $( ) before the one that holds them"""
    out, words, targets, word, stdin, waiting = [], [], [], None, None, []
    expect = ""
    i, n = 0, len(text)

    def end_word():
        nonlocal word, expect, stdin
        if word is None:
            return
        if expect == ">":
            targets.append(word)
        elif expect == "<<<":
            stdin = word
        elif expect != "<":
            words.append(word)
        word, expect = None, ""

    def end_command():
        nonlocal words, targets, stdin
        end_word()
        if words or targets:
            out.append(Command(words, targets, stdin))
        words, targets, stdin = [], [], None

    def inner(at):
        """$( ), ${ }, $(( )) or ` ` at this place: (its raw text, where it ends)"""
        if text[at] == "`":
            end = text.find("`", at + 1)
            end = n if end < 0 else end
            out.extend(commands(text[at + 1:end]))
            return f"$({text[at + 1:end]})", end + 1
        if text.startswith("$((", at):
            end = text.find("))", at)
            return UNKNOWN, n if end < 0 else end + 2
        if text.startswith("$(", at):
            end = closing(text, at + 2, "(", ")")
            out.extend(commands(text[at + 2:end]))
            return text[at:end + 1], end + 1
        end = closing(text, at + 2, "{", "}")
        return text[at:end + 1], end + 1

    while i < n:
        c = text[i]
        if c == "\\":
            if text[i + 1:i + 2] != "\n":
                word = (word or "") + text[i + 1:i + 2]
            i += 2
        elif c == "'":
            end = text.find("'", i + 1)
            end = n if end < 0 else end
            word = (word or "") + text[i + 1:end].replace("$", QUOTED_DOLLAR).replace("~", QUOTED_TILDE)
            i = end + 1
        elif c == '"':
            i, word = i + 1, word or ""
            while i < n and text[i] != '"':
                if text[i] == "\\" and i + 1 < n:
                    word += (QUOTED_DOLLAR if text[i + 1] == "$" else text[i + 1]) if text[i + 1] in '$`"\\\n' else text[i:i + 2]
                    i += 2
                elif text[i] == "`" or text[i] == "$" and text[i + 1:i + 2] in ("(", "{"):
                    raw, i = inner(i)
                    word += raw
                else:
                    word += QUOTED_TILDE if text[i] == "~" else text[i]
                    i += 1
            i += 1
        elif c == "`" or c == "$" and text[i + 1:i + 2] in ("(", "{"):
            raw, i = inner(i)
            word = (word or "") + raw
        elif c == "#" and word is None:
            end = text.find("\n", i)
            i = n if end < 0 else end
        elif c == "\n":
            end_word()
            i += 1
            for mark, strip, whose in waiting:
                body = []
                while i < n:
                    end = text.find("\n", i)
                    end = n if end < 0 else end
                    line, i = text[i:end], end + 1
                    if (line.lstrip("\t") if strip else line) == mark:
                        break
                    body.append(line)
                body = "\n".join(body)
                if whose == len(out):
                    stdin = body
                else:
                    out[whose] = out[whose]._replace(stdin=body)
            waiting = []
            end_command()
        elif c in " \t":
            end_word()
            i += 1
        elif m := re.compile(r"<<<|<<-?[ \t]*(['\"]?)([\w.-]+)\1|\d*<(?!\()|&>>?|\d*>>?[|&]?(?!\()").match(text, i):
            if m[0][0].isdigit() and word is not None:
                word, i = word + c, i + 1
                continue
            end_word()
            i = m.end()
            if m[0] == "<<<":
                expect = "<<<"
            elif m[0].startswith("<<"):
                waiting.append((m[2], m[0].startswith("<<-"), len(out)))
            else:
                expect = "<" if "<" in m[0] else ">"
        elif c in ";&|()":
            end_command()
            i += 1
        else:
            word = (word or "") + c
            i += 1
    end_command()
    return out


class Look:
    def __init__(self, cwd, names=None, files=None, nested=False, script="", deep=0):
        self.cwd, self.files, self.nested, self.script, self.deep = cwd, files if files is not None else {}, nested, script, deep
        self.names = dict(names) if names is not None else {
            "HOME": HOME, "XDG_CONFIG_HOME": f"{HOME}/.config", "XDG_STATE_HOME": f"{HOME}/.local/state",
            "XDG_DATA_HOME": f"{HOME}/.local/share", "PWD": cwd}

    def value(self, word):
        def of(m):
            name, rest = m[1] or m[3], m[2] or ""
            if name in self.names:
                return self.names[name]
            other = re.match(r":?[-=](.*)", rest, re.S)
            return self.value(other[1]) if other else UNKNOWN

        word = re.sub(r"\$(?:\{=?(\w+)([^}]*)\}|(\w+))", of, word)
        if word == "~" or word.startswith("~/"):
            word = self.names.get("HOME", HOME) + word[1:]
        return word.replace(QUOTED_DOLLAR, "$").replace(QUOTED_TILDE, "~")

    def path(self, word):
        word = self.value(word)
        return os.path.normpath(os.path.join(self.cwd, word)) if word and "$(" not in word else ""

    def own(self, word):
        """whether this path is a setting of the owner, or holds all of them"""
        whole = self.path(word)
        path = re.sub(r"/[^/]*[*?\[{].*$", "", whole)
        inside = any(path == p or path.startswith(p + "/") for p in (f"{HOME}/.config", f"{HOME}/.local"))
        return UNKNOWN not in path.split("/.config")[0].split("/.local")[0] and (inside or path == HOME and (path == whole or whole.endswith("*")))

    def text_of(self, path):
        if path in self.files:
            return self.files[path]
        try:
            if not os.path.isfile(path) or os.path.getsize(path) > 400_000:
                return None
            with open(path, "rb") as f:
                raw = f.read()
            return None if b"\0" in raw[:1000] else raw.decode(errors="replace")
        except OSError:
            return None

    def started(self, path, arguments, shell, sourced=False):
        """what is wrong in the file it starts"""
        text = self.text_of(path)
        if text is None or self.deep >= DEEP:
            return ""
        code = [l for l in text.splitlines() if l.strip() and not re.match(r"\s*(#|\"\"\")", l)]
        if GUARD.search("\n".join(code[:12])) and not self.nested:
            return ""
        first = text.partition("\n")[0]
        if not shell and "python" in first or path.endswith(".py"):
            return self.python(text, path)
        if not shell and not re.match(r"#!.*\b(ba|z|da)?sh\b", first) and not path.endswith(".sh"):
            return ""
        look = Look(self.cwd, self.names, self.files, self.nested, path, self.deep + 1)
        look.names.update({str(i): self.value(a) for i, a in enumerate(arguments, 1)}, **{"0": path})
        wrong = look.text(text)
        if sourced:
            self.names.update(look.names)
        return wrong

    def python(self, text, path=""):
        m = IN_PYTHON.search(text)
        return f"{m[0][:90]!r}" + (f" in {path}" if path else "") if m else ""

    def text(self, text):
        before = []
        for c in commands(text):
            wrong = self.one(c, before)
            if wrong:
                return wrong if " in /" in wrong or not self.script else f"{wrong} in {self.script}"
            before = c.words
        return ""

    def assign(self, word):
        m = re.match(r"(\w+)\+?=(.*)$", word, re.S)
        if m:
            self.names[m[1]] = self.value(m[2])
            self.nested = self.nested or m[1] == "MUDA_NESTED" and not self.script
        return bool(m)

    def one(self, c, before):
        for target in c.targets:
            if self.own(target):
                return f"> {self.value(target)}"
        words = list(c.words)
        kept = dict(self.names)
        while words and (words[0] in KEYWORDS or re.match(r"\w+\+?=", words[0])):
            if words[0] not in KEYWORDS:
                self.assign(words[0])
            words.pop(0)
        if not words:
            return ""
        try:
            return self.program(words, c, before)
        finally:
            if words[0] not in SETS | SOURCES | {"for", "cd"} and any(re.match(r"\w+=", w) for w in c.words[:1]):
                self.names = kept

    def program(self, words, c, before):
        if words[0].startswith("$") and " " in self.value(words[0]).strip() and "$(" not in words[0]:
            words = self.value(words[0]).split() + words[1:]
        name, rest = os.path.basename(self.value(words[0])), words[1:]
        if name in SETS:
            for w in rest:
                self.assign(w)
            return ""
        if name == "for" and len(rest) > 2 and rest[1] == "in":
            values = [self.value(w) for w in rest[2:]]
            self.names[rest[0]] = next((v for v in values if self.own(v) or NAMED.search(v)), values[0])
            return ""
        if name == "cd":
            self.cwd = self.path(rest[-1]) or self.cwd if rest else HOME
            return ""
        if name in WRAPPERS:
            return self.wrapped(name, rest, c, before)
        if name == "lab":
            return f"tools/nested/lab {rest[0]}, which is for the inside: it ends every qs" if rest[:1] and self.value(rest[0]) in INSIDE else ""
        if name == "muda":
            asked = [self.value(w) for w in rest[:2]]
            changes = asked[:1] and (asked[0] in INSTALLS or asked[0] == "shell" and asked[1:] not in ([], ["status"]))
            elsewhere = self.names.get("HOME") != HOME or "--look" in rest or "--help" in rest
            return f"muda {' '.join(asked)}" if changes and not elsewhere else ""
        if name in MACHINES:
            return ""
        if name in ("trap", "eval"):
            return self.text(self.value(" ".join(rest) if name == "eval" else rest[0] if rest else ""))
        if name in SHELLS:
            return self.shell(rest, c)
        if name in SOURCES and rest:
            return self.started(self.path(rest[0]), rest[1:], True, sourced=True)
        if name.startswith("python"):
            script = next((i for i, w in enumerate(rest) if not w.startswith("-")), None)
            if "-c" in rest[:3]:
                return self.python(self.value(rest[rest.index("-c") + 1]) if len(rest) > rest.index("-c") + 1 else "")
            return self.started(self.path(rest[script]), rest[script + 1:], False) if script is not None else self.python(c.stdin or "")
        self.remember(name, rest, c)
        return self.harm(name, rest, before) or ("/" in words[0] and self.started(self.path(words[0]), rest, False) or "")

    def wrapped(self, name, rest, c, before):
        """the program behind env, timeout, nohup ..."""
        i = 1 if name == "flock" else 0
        while i < len(rest):
            w = rest[i]
            if re.match(r"\w+=", w):
                self.assign(w)
            elif w in VALUED or w == "-n" and name in ("nice", "ionice", "xargs"):
                i += 1
            elif not re.match(r"-|\d+(\.\d+)?[smhd]?$", w) and not (name in ("until-ok", "timeout") and w.startswith("$") and i == 0):
                return self.program(rest[i:], c, before)
            i += 1
        return ""

    def shell(self, rest, c):
        if any(re.match(r"-\w*n", w) for w in rest[:1]):
            return ""
        i = 0
        while i < len(rest) and re.match(r"[-+]\w", rest[i]):
            if "c" in rest[i] and not rest[i].startswith("--"):
                inner = Look(self.cwd, self.names, self.files, self.nested, self.script, self.deep)
                text = rest[i + 1] if i + 1 < len(rest) else ""
                return inner.text(self.value(text))
            i += 2 if rest[i] in ("-o", "+o", "-O") else 1
        if i < len(rest) and rest[i] != "-":
            return self.started(self.path(rest[i]), rest[i + 1:], True)
        return self.text(c.stdin) if c.stdin else ""

    def remember(self, name, rest, c):
        """a script that this very command writes and then starts"""
        targets = c.targets + (rest if name == "tee" else [])
        text = c.stdin if name in ("cat", "tee") else "\n".join(self.value(w) for w in rest) if name in ("echo", "printf") else None
        if text is None:
            text = next((t for t in (self.text_of(self.path(w)) for w in rest[-3:] if "." in w) if t is not None), None) \
                if name in ("sed", "cat", "cp", "mv", "awk") else None
            targets = targets or (rest[-1:] if name in ("cp", "mv") else [])
        for t in targets if text is not None else []:
            self.files[self.path(t)] = text

    def harm(self, name, rest, before):
        plain = [self.value(w) for w in rest]
        said = f"{name} {' '.join(plain)}"[:100].replace(UNKNOWN, "…")
        if name in KILLS:
            full, names, skip = any(re.match(r"-\w*f", w) for w in plain), [], False
            for w in plain:
                if skip or w.startswith("-"):
                    if not skip and re.match(r"-(P|-parent)", w):
                        return ""
                    skip = not skip and w in ("-u", "-U", "-G", "-g", "-t", "-s", "-F", "--signal", "--user")
                    continue
                names.append(w)
            exact = any(re.match(r"-\w*x", w) for w in plain)
            names = names or [w for w in before[1:] if NAMED.search(w)]
            return said if any(self.meets(p, full, exact or name == "killall") for p in names) else ""
        if name == "kill":
            if any(w in ("-0", "-l") for w in plain):
                return ""
            by_name = r"\b(?:pgrep|pidof)\b[^|;)]*"
            found = [w for w in plain if any(NAMED.search(m) for m in re.findall(by_name, w))]
            piped = before and before[0] in ("pgrep", "pidof") and NAMED.search(" ".join(before)) and not plain
            return said if found or piped else ""
        if name == "hyprctl":
            asked = " ".join(plain)
            return said if re.search(r"(^|[\s;])(dispatch\s+exit|reload)\b|dsp\.exit\b", asked) else ""
        if name == "systemctl" and "--user" in plain:
            asked = [w for w in plain if not w.startswith("-")]
            return said if asked and asked[0] in STOPS and not (asked[1:] and all(re.search(r"\.(scope|slice)$", u) for u in asked[1:])) else ""
        paths = [w for w in rest if not w.startswith("-")]
        if name == "sed":
            return said if any(re.match(r"-\w*i|--in-place", w) for w in plain) and any(self.own(w) for w in paths[1:]) else ""
        if name == "find":
            return said if re.search(r"-delete|-exec(dir)?\s+(rm|mv)\b", " ".join(plain)) and any(self.own(w) for w in paths[:1]) else ""
        if name in WRITES:
            return said if any(self.own(w) for w in (paths if name in ALL_ARGUMENTS else paths[-1:])) else ""
        return ""

    def meets(self, pattern, full, exact):
        if NAMED.search(pattern):
            return True
        try:
            return any((re.fullmatch if exact else re.search)(pattern, d) for d in (DESKTOP if full else DESKTOP[:3]))
        except re.error:
            return False


def refusal(cmd, cwd):
    try:
        wrong = Look(cwd).text(cmd)
    except (RecursionError, IndexError, ValueError, TypeError) as fault:
        wrong = "" if not re.search(r"\b(pkill|killall)\b[^\n;|]*\b(qs|quickshell|Hyprland)\b", cmd) else f"not to be read ({fault})"
    if not wrong:
        return ""
    return (f"Outside the lab this hits the desktop of the owner: {wrong}. Run it inside: `tools/nested/lab do NAME ...`, a script there too. "
            "End a program of yours by the pid that its start gave you. No `# why:` opens this.")


def main():
    if len(sys.argv) > 1:
        return print(refusal(sys.argv[1], os.getcwd()) or "let through")
    asked = json.load(sys.stdin)
    given = (asked.get("toolCall") or {}).get("args") or {}
    why = refusal(str(given.get("CommandLine") or ""), given.get("Cwd") or asked.get("cwd") or os.getcwd())
    if why:
        print(json.dumps({"decision": "deny", "reason": why}))


if __name__ == "__main__":
    main()
