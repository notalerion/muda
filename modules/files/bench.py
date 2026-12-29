#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Reproducible Dolphin speed benchmark for docs/tasks/43-files.md item 3.

Run inside a nested Wayland/Hyprland session:
    tools/nested/session python3 modules/files/bench.py --runs 10 --files 10000

Measures before (stock Dolphin) vs after (muda windows / nothing profile):
1. First window time-to-map (ms)
2. Resident memory VmRSS (MiB) after map/settle
3. Time to open and settle a folder containing N files (default 10,000)
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any

MODULE_ROOT = Path(__file__).resolve().parent
if str(MODULE_ROOT) not in sys.path:
    sys.path.insert(0, str(MODULE_ROOT))

import apply as files_apply  # noqa: E402


def read_rss_mib(pid: int) -> float:
    try:
        for line in Path(f"/proc/{pid}/status").read_text(encoding="utf-8").splitlines():
            if line.startswith("VmRSS:"):
                kb = int(line.split()[1])
                return kb / 1024.0
    except OSError:
        pass
    return 0.0


def dolphin_window_count() -> int:
    proc = subprocess.run(
        ["hyprctl", "-j", "clients"],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        return 0
    try:
        clients = json.loads(proc.stdout or "[]")
    except json.JSONDecodeError:
        return 0
    return sum(1 for c in clients if c.get("class") in ("org.kde.dolphin", "dolphin"))


def create_large_folder(folder: Path, count: int) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    for i in range(count):
        (folder / f"item-{i:05d}.txt").write_bytes(b"muda-bench\n")


def measure_one_run(cmd: list[str], env: dict[str, str], timeout_s: float = 15.0) -> dict[str, float]:
    before_count = dolphin_window_count()
    t0 = time.monotonic()
    proc = subprocess.Popen(
        cmd,
        env=env,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    mapped_ms = -1.0
    try:
        deadline = t0 + timeout_s
        while time.monotonic() < deadline:
            if dolphin_window_count() > before_count:
                mapped_ms = (time.monotonic() - t0) * 1000.0
                break
            if proc.poll() is not None:
                break
            time.sleep(0.02)

        # Wait briefly for directory listing to settle before reading RSS
        time.sleep(0.6)
        rss_mib = read_rss_mib(proc.pid)
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=3.0)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait(timeout=2.0)
        # Ensure window unmaps before next run
        for _ in range(30):
            if dolphin_window_count() <= before_count:
                break
            time.sleep(0.05)

    return {"ms": mapped_ms, "rss_mib": rss_mib}


def summarize(samples: list[dict[str, float]]) -> dict[str, float]:
    ms = [s["ms"] for s in samples if s["ms"] >= 0]
    rss = [s["rss_mib"] for s in samples if s["rss_mib"] > 0]
    return {
        "runs": len(ms),
        "ms_median": round(statistics.median(ms), 1) if ms else -1.0,
        "ms_min": round(min(ms), 1) if ms else -1.0,
        "ms_max": round(max(ms), 1) if ms else -1.0,
        "rss_median_mib": round(statistics.median(rss), 1) if rss else 0.0,
    }


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Benchmark Dolphin before vs after muda files config")
    ap.add_argument("--runs", type=int, default=10)
    ap.add_argument("--files", type=int, default=10000)
    ap.add_argument("--style", choices=("windows", "nothing"), default="windows")
    ap.add_argument("--mode", choices=("dark", "light"), default="dark")
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args(argv)

    if not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        print("bench.py must run inside tools/nested/session (HYPRLAND_INSTANCE_SIGNATURE missing)", file=sys.stderr)
        return 2
    if shutil.which("dolphin") is None:
        print("dolphin not installed", file=sys.stderr)
        return 2

    with tempfile.TemporaryDirectory(prefix="muda-files-bench-") as tmp_str:
        tmp = Path(tmp_str)
        small_dir = tmp / "small"
        large_dir = tmp / "large"
        small_dir.mkdir()
        (small_dir / "readme.txt").write_text("hello\n", encoding="utf-8")
        create_large_folder(large_dir, args.files)

        # Stock ("before") isolated dirs
        stock_cfg = tmp / "stock_cfg"
        stock_data = tmp / "stock_data"
        stock_cfg.mkdir()
        stock_data.mkdir()
        stock_env = dict(os.environ)
        stock_env["XDG_CONFIG_HOME"] = str(stock_cfg)
        stock_env["XDG_DATA_HOME"] = str(stock_data)

        # Styled ("after") isolated dirs
        muda_cfg = tmp / "muda_cfg"
        muda_data = tmp / "muda_data"
        muda_state = tmp / "muda_state"
        res = files_apply.apply_style(
            args.style,
            mode=args.mode,
            config_dir=muda_cfg,
            data_dir=muda_data,
            state_dir=muda_state,
            consent_granted=False,
        )
        launch = res["launch"]
        muda_env = dict(os.environ)
        muda_env["XDG_CONFIG_HOME"] = str(muda_cfg)
        muda_env["XDG_DATA_HOME"] = str(muda_data)
        muda_env["XDG_STATE_HOME"] = str(muda_state)

        before_small = [measure_one_run(["dolphin", str(small_dir)], stock_env) for _ in range(args.runs)]
        after_small = [measure_one_run([launch, str(small_dir)], muda_env) for _ in range(args.runs)]
        before_large = [measure_one_run(["dolphin", str(large_dir)], stock_env) for _ in range(args.runs)]
        after_large = [measure_one_run([launch, str(large_dir)], muda_env) for _ in range(args.runs)]

        out: dict[str, Any] = {
            "style": args.style,
            "mode": args.mode,
            "runs": args.runs,
            "fileCount": args.files,
            "firstWindow": {"before": summarize(before_small), "after": summarize(after_small)},
            "largeFolder": {"before": summarize(before_large), "after": summarize(after_large)},
        }

    if args.json:
        print(json.dumps(out, indent=2))
    else:
        print(f"Benchmark ({args.style}/{args.mode}, {args.runs} runs, {args.files} files):")
        print("|Metric|Before (stock)|After (muda)|")
        print("|---|---|---|")
        fw_b, fw_a = out["firstWindow"]["before"], out["firstWindow"]["after"]
        lf_b, lf_a = out["largeFolder"]["before"], out["largeFolder"]["after"]
        print(f"|First window map (median ms)|{fw_b['ms_median']}|{fw_a['ms_median']}|")
        print(f"|First window RAM (median MiB)|{fw_b['rss_median_mib']}|{fw_a['rss_median_mib']}|")
        print(f"|{args.files}-file folder map (median ms)|{lf_b['ms_median']}|{lf_a['ms_median']}|")
        print(f"|{args.files}-file folder RAM (median MiB)|{lf_b['rss_median_mib']}|{lf_a['rss_median_mib']}|")
    return 0


if __name__ == "__main__":
    sys.exit(main())
