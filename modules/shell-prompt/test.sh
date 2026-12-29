#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Verifies zsh prompt styles, security against prompt injection, duration timer,
# LANG=C fallback, runOnOpen parsing, and startup latency (with and without fetch).
set -euo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
tmproot="$(mktemp -d)"
trap 'rm -rf "$tmproot"' EXIT

export HOME="$tmproot/home"
export XDG_CONFIG_HOME="$tmproot/config"
export XDG_CACHE_HOME="$tmproot/cache"
export XDG_STATE_HOME="$tmproot/state"
export XDG_RUNTIME_DIR="$tmproot/runtime"
mkdir -p "$HOME/sub" "$XDG_CONFIG_HOME/muda/fetch" "$XDG_CACHE_HOME" "$XDG_STATE_HOME" "$XDG_RUNTIME_DIR"

# 1. Syntax check all zsh files
zsh -n "$here/zsh/init.zsh"
for pf in "$here"/zsh/prompts/*.zsh; do
    zsh -n "$pf"
done

printf 'source "%s/zsh/init.zsh"\n' "$here" > "$HOME/.zshrc"

# Warm caches once (zcompdump + zoxide + fetch config cache)
zsh -i -c 'exit' >/dev/null 2>&1
MUDA_PROFILE=windows bash "$here/../fetch/run.sh" --pipe true >/dev/null 2>&1 || true

# 2. Measure 20 runs to first prompt in a real PTY: both without fetch and with fetch on
python3 - <<'PY'
import os, pty, select, subprocess, time

def measure_pty(extra_env, runs=20):
    marker = b"__MUDA_PROMPT_READY__"
    env = os.environ.copy()
    env.update(extra_env)
    env["SHLVL"] = "0"
    env.pop("MUDA_FETCH_SHOWN", None)
    env.pop("TMUX", None)
    env.pop("STY", None)
    env.pop("SSH_CONNECTION", None)
    env.pop("SSH_TTY", None)
    # Write a tiny user.zsh hook that prints marker in precmd (right as first prompt draws) and exits
    user_dir = os.path.join(env["XDG_CONFIG_HOME"], "muda", "zsh")
    os.makedirs(user_dir, exist_ok=True)
    user_zsh = os.path.join(user_dir, "user.zsh")
    with open(user_zsh, "w", encoding="utf-8") as f:
        f.write('_muda_bench_done() { print -r -- "__MUDA_PROMPT_READY__"; exit 0; }\nadd-zsh-hook precmd _muda_bench_done\n')
    times = []
    try:
        for _ in range(runs):
            master, slave = pty.openpty()
            t0 = time.perf_counter()
            p = subprocess.Popen(["zsh", "-i"], stdin=slave, stdout=slave, stderr=slave, env=env, close_fds=True)
            os.close(slave)
            buf = b""
            deadline = t0 + 5.0
            while time.perf_counter() < deadline:
                r, _, _ = select.select([master], [], [], 0.2)
                if r:
                    try:
                        chunk = os.read(master, 4096)
                    except OSError:
                        break
                    if not chunk:
                        break
                    buf += chunk
                    if marker in buf:
                        break
                elif p.poll() is not None:
                    break
            dt = (time.perf_counter() - t0) * 1000.0
            os.close(master)
            p.wait(timeout=2)
            if marker not in buf:
                raise SystemExit(f"FAIL: prompt did not reach ready marker: {buf!r}")
            times.append(dt)
    finally:
        if os.path.exists(user_zsh):
            os.remove(user_zsh)
    times.sort()
    return times

no_fetch = measure_pty({"MUDA_NO_AUTO_FETCH": "1", "MUDA_PROFILE": "windows"})
with_fetch = measure_pty({"MUDA_PROFILE": "windows"})

def fmt(label, t):
    med = t[len(t) // 2]
    avg = sum(t) / len(t)
    print(f"{label} (20 runs): min={t[0]:.1f}ms median={med:.1f}ms p95={t[18]:.1f}ms max={t[-1]:.1f}ms avg={avg:.1f}ms")
    return med

med_no = fmt("zsh to first prompt (no fetch)", no_fetch)
med_yes = fmt("zsh to first prompt (with fetch)", with_fetch)
print(f"fetch delta (median): +{med_yes - med_no:.1f}ms")
if med_no >= 100.0:
    raise SystemExit(f"FAIL: median startup without fetch {med_no:.1f}ms >= 100ms")
PY

# 3. Security test: untrusted branch name and folder name with PROMPT_SUBST explicitly ON
# Explicitly run with </dev/null (no TTY) so non-interactive checks never emit "can not change option: zle".
mal_dir="$HOME/f\$(touch $tmproot/ran-folder)"
mkdir -p "$mal_dir/.git"
printf 'ref: refs/heads/x$(touch %s/ran-branch)\n' "$tmproot" > "$mal_dir/.git/HEAD"

for p in default nothing windows; do
    errfile="$tmproot/sec-$p.err"
    out="$(cd "$mal_dir" && MUDA_PROFILE="$p" zsh -i -c 'setopt PROMPT_SUBST; _muda_precmd; print -r -- "${(%)PROMPT}"' </dev/null 2>"$errfile")"
    if [[ -s "$errfile" ]]; then
        echo "FAIL: stderr in security test [$p]: $(cat "$errfile")" >&2
        exit 1
    fi
    if [[ -e "$tmproot/ran-branch" || -e "$tmproot/ran-folder" ]]; then
        echo "FAIL: prompt executed command from git branch or folder name in profile '$p'!" >&2
        exit 1
    fi
    [[ "$out" == *'x$(touch '* ]]
    if [[ "$p" == "windows" ]]; then
        [[ "$out" == *'f$(touch '* ]]
    fi
done

# 4. Duration timer test (>= 2s must not error with unknown function: int)
dur_err="$tmproot/dur.err"
dur_out="$(MUDA_PROFILE=default zsh -i -c '_MUDA_CMD_START=$(( EPOCHREALTIME - 3.7 )); _muda_precmd; print -r -- "D1=$_MUDA_LAST_DURATION"; _MUDA_CMD_START=$(( EPOCHREALTIME - 65.4 )); _muda_precmd; print -r -- "D2=$_MUDA_LAST_DURATION"' </dev/null 2>"$dur_err")"
echo "duration check: $dur_out"
if [[ -s "$dur_err" ]]; then
    echo "FAIL: duration stderr: $(cat "$dur_err")" >&2
    exit 1
fi
[[ "$dur_out" == *"D1=3s"* ]]
[[ "$dur_out" == *"D2=1m5s"* ]]

# 5. LANG=C / non-UTF-8 fallback test (must produce clean ASCII prompt with zero stderr)
for p in default nothing windows; do
    c_err="$tmproot/langc-$p.err"
    c_out="$(cd "$HOME/sub" && LC_ALL=C LANG=C MUDA_PROFILE="$p" zsh -i -c '_muda_precmd; print -r -- "${(%)PROMPT}"' </dev/null 2>"$c_err")"
    if [[ -s "$c_err" ]]; then
        echo "FAIL: LANG=C stderr in [$p]: $(cat "$c_err")" >&2
        exit 1
    fi
    if [[ -z "$c_out" ]]; then
        echo "FAIL: LANG=C empty prompt in [$p]" >&2
        exit 1
    fi
done

# 6. runOnOpen JSON matching test (must NOT false-positive on later "enabled": false)
python3 - <<'PY'
import os, pty, select, subprocess, time

def run_tty_fetch_check(settings_json):
    cfg_path = os.path.join(os.environ["XDG_CONFIG_HOME"], "muda", "fetch", "settings.json")
    with open(cfg_path, "w", encoding="utf-8") as f:
        f.write(settings_json)
    env = os.environ.copy()
    env["SHLVL"] = "0"
    env["MUDA_PROFILE"] = "windows"
    env.pop("MUDA_FETCH_SHOWN", None)
    env.pop("MUDA_NO_AUTO_FETCH", None)
    env.pop("MUDA_KITTY_SPLIT", None)
    env.pop("TMUX", None)
    env.pop("STY", None)
    env.pop("SSH_CONNECTION", None)
    env.pop("SSH_TTY", None)
    user_dir = os.path.join(env["XDG_CONFIG_HOME"], "muda", "zsh")
    os.makedirs(user_dir, exist_ok=True)
    user_zsh = os.path.join(user_dir, "user.zsh")
    with open(user_zsh, "w", encoding="utf-8") as f:
        f.write('fastfetch() { print -r -- "FETCH_INVOKED"; }\n_muda_t_done() { print -r -- "DONE"; exit 0; }\nadd-zsh-hook precmd _muda_t_done\n')
    try:
        master, slave = pty.openpty()
        p = subprocess.Popen(["zsh", "-i"], stdin=slave, stdout=slave, stderr=slave, env=env, close_fds=True)
        os.close(slave)
        buf = b""
        deadline = time.perf_counter() + 5.0
        while time.perf_counter() < deadline:
            r, _, _ = select.select([master], [], [], 0.2)
            if r:
                try:
                    chunk = os.read(master, 4096)
                except OSError:
                    break
                if not chunk:
                    break
                buf += chunk
                if b"DONE" in buf:
                    break
            elif p.poll() is not None:
                break
        os.close(master)
        p.wait(timeout=2)
        return b"FETCH_INVOKED" in buf
    finally:
        if os.path.exists(user_zsh):
            os.remove(user_zsh)
        if os.path.exists(cfg_path):
            os.remove(cfg_path)

assert run_tty_fetch_check('{"runOnOpen": true, "lines": {"wm": {"enabled": false}}}') is True, \
    "FAIL: runOnOpen=true with later enabled=false wrongly suppressed fetch"
assert run_tty_fetch_check('{\n  "runOnOpen" : false ,\n  "lines": {}\n}') is False, \
    "FAIL: runOnOpen=false failed to suppress fetch"
assert run_tty_fetch_check('{"runOnOpen": false}') is False, \
    "FAIL: compact runOnOpen=false failed to suppress fetch"
print("runOnOpen check: PASS")
PY

# 7. Verify all 3 prompts render cleanly and windows prompt draws PS C:\Users\... while keeping real PWD
for p in default nothing windows; do
    out="$(cd "$HOME/sub" && MUDA_PROFILE="$p" zsh -i -c '_muda_precmd; print -r -- "PROMPT=${(%)PROMPT}|PWD=$PWD"' </dev/null 2>&1)"
    echo "prompt[$p]: $out"
    [[ "$out" == *"PWD=$HOME/sub"* ]]
    if [[ "$p" == "windows" ]]; then
        [[ "$out" == *"PS C:\\Users\\"* ]]
        [[ "$out" == *"\\sub> "* ]]
    fi
done

# 8. Verify git branch detection (zero-fork .git/HEAD) and history/fastfetch wiring
mkdir -p "$HOME/repo/.git"
printf 'ref: refs/heads/feat-test\n' > "$HOME/repo/.git/HEAD"
git_out="$(cd "$HOME/repo" && MUDA_PROFILE=default zsh -i -c '_muda_precmd; print -r -- "BRANCH=$_MUDA_GIT_BRANCH|PROMPT=${(%)PROMPT}|HIST=$(setopt | tr "\n" " ")|FF=$(whence -w fastfetch)"' </dev/null 2>&1)"
echo "git check: $git_out"
[[ "$git_out" == *"BRANCH=feat-test"* ]]
[[ "$git_out" == *"feat-test"* ]]
[[ "$git_out" == *"histignorespace"* ]]
[[ "$git_out" == *"sharehistory"* ]]
[[ "$git_out" == *"FF=fastfetch: function"* ]]

echo "PASS: zsh startup (<100ms), prompt-injection safety, duration timer, LANG=C fallback, runOnOpen, and prompts verified"
