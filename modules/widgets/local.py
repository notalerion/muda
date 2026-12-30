# SPDX-License-Identifier: GPL-3.0-or-later
"""The two widgets.py commands of the GitHub year: it is read through the `gh` that is signed in."""

import json
import re
import subprocess
import sys

NAME = re.compile(r"[A-Za-z0-9-]{1,39}")


class Problem(Exception):
    pass


def run(*command, seconds=20):
    try:
        done = subprocess.run(command, capture_output=True, text=True, timeout=seconds, stdin=subprocess.DEVNULL)
    except FileNotFoundError as e:
        raise Problem(f"{command[0]} is not installed") from e
    except subprocess.TimeoutExpired as e:
        raise Problem("No answer in time") from e
    return done.returncode, done.stdout, done.stderr


def ask_github(query, **values):
    code, out, err = run("gh", "api", "graphql", "-f", f"query={query}", *(x for k, v in values.items() for x in ("-f", f"{k}={v}")))
    if code != 0:
        if "auth login" in err or "401" in err:
            raise Problem("Sign in once with: gh auth login")
        raise Problem("This user is not known" if "Could not resolve" in err else "No answer from github.com")
    return json.loads(out)["data"]


def github(user):
    """The last 53 weeks, one number a day, oldest first; the first day is a Sunday"""
    if user and not NAME.fullmatch(user):
        raise Problem("This user is not known")
    part = "{login contributionsCollection{contributionCalendar{totalContributions weeks{contributionDays{date contributionCount}}}}}"
    said = ask_github(f"query($u:String!){{who:user(login:$u){part}}}", u=user) if user else ask_github(f"{{who:viewer{part}}}")
    year = said["who"]["contributionsCollection"]["contributionCalendar"]
    days = [d for w in year["weeks"] for d in w["contributionDays"]]
    return {"user": said["who"]["login"], "total": year["totalContributions"], "first": days[0]["date"], "days": [d["contributionCount"] for d in days]}


def tune(levels):
    """A year as a music box plays it: 53 letters a day of the week, "a" for silence to "k" for loud, monday lowest"""
    if not re.fullmatch(r"[a-k]{371}", levels):
        raise Problem("This is not a year")
    import array
    import math
    import tempfile
    import wave
    rate, step = 22050, 0.17
    sound = array.array("f", bytes(4 * int(rate * (53 * step + 1.4))))
    for day, tone in enumerate((261.6, 293.7, 329.6, 392.0, 440.0, 523.3, 587.3)):
        # A tooth of steel: the tone, a high one that dies at once, and the click
        long_ = int(rate * 1.2)
        ring = [math.exp(-4.2 * i / rate) * math.sin(6.28319 * 2 * tone * i / rate) + 0.35 * math.exp(-13 * i / rate) * math.sin(6.28319 * 10.8 * tone * i / rate) for i in range(long_)]
        for week in range(53):
            loud = (ord(levels[week * 7 + day]) - 97) / 10
            if loud:
                at = int(rate * step * week) + day * 90
                for i in range(min(long_, len(sound) - at)):
                    sound[at + i] += loud * ring[i]
    top = max(1.0, max(map(abs, sound)))
    with tempfile.NamedTemporaryFile(suffix=".wav") as file:
        with wave.open(file, "wb") as out:
            out.setnchannels(1)
            out.setsampwidth(2)
            out.setframerate(rate)
            out.writeframes(array.array("h", (int(15000 * v / top) for v in sound)).tobytes())
        file.flush()
        run("pw-play", "--volume", "0.5", file.name, seconds=30)
    return {}


WAYS = {"github": (github, 1), "tune": (tune, 1)}


def main(args):
    way, count = WAYS[args[0]]
    if len(args) != count + 1:
        sys.exit(f"{args[0]}: {count} values")
    try:
        said = {"ok": True, **way(*args[1:])}
    except Problem as e:
        said = {"ok": False, "error": str(e)}
    except Exception as e:  # an answer in a form nobody thought of
        print(f"widgets: {type(e).__name__}: {e}", file=sys.stderr)
        said = {"ok": False, "error": "The answer cannot be read"}
    print(json.dumps(said))
    sys.exit()
