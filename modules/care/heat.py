# SPDX-License-Identifier: GPL-3.0-or-later
"""Whether the processor slows itself down because it is hot, as plugins/muda-core measures it. Asks without root."""

import json
import subprocess
from pathlib import Path

CORE = Path(__file__).resolve().parents[2] / "build/plugins/muda-core"


def begin():
    """Looks for the next two seconds."""
    try:
        return subprocess.Popen([CORE, "task-monitor", "--held"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL, text=True)
    except OSError:
        return None


def held_back(asked):
    """What to say of a processor that slows itself down; None where this computer does not tell."""
    if not asked:
        return None
    try:
        held = json.loads(asked.communicate(timeout=8)[0])
    except subprocess.TimeoutExpired:
        asked.kill()
        asked.communicate()
        return None
    except ValueError:
        return None
    if not held or not held["much"] and held["since_start"] is None:
        return None
    return {"id": "held", "state": "bad" if held["much"] else "good", "detail": "", "fix": "",
            "share": round(100 * held["seconds"] / held["over"]), "since": held["since_start"]}
