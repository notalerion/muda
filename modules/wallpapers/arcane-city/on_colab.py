#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Runs film.py on a card of Google Colab and brings the files back. on_colab.py OUT [what film.py takes]

Needs the `colab` command, signed in once by hand (`colab sessions`). Only the files of this folder are sent.
"""
import json
import pathlib
import subprocess
import sys
import tarfile
import tempfile

HERE = pathlib.Path(__file__).parent
SESSION = "muda-city"

THERE = '''
import json, os, pathlib, subprocess, sys, tarfile
want = json.loads(%r)
os.chdir("/content")
tarfile.open("city.tar").extractall("city", filter="data")
subprocess.run("apt-get -qq install -y libegl1 libopengl0 libglvnd0 ffmpeg >/dev/null 2>&1; pip -q install PyOpenGL pillow numpy", shell=True)
vendor = pathlib.Path("/usr/share/glvnd/egl_vendor.d/10_nvidia.json")
if not vendor.exists():
    vendor.parent.mkdir(parents=True, exist_ok=True)
    vendor.write_text('{"file_format_version": "1.0.0", "ICD": {"library_path": "libEGL_nvidia.so.0"}}')
run = subprocess.Popen([sys.executable, "-B", "city/film.py", "out"] + want, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
for line in run.stdout:
    print(line, end="", flush=True)
code = run.wait()
with tarfile.open("out.tar", "w") as t:
    for f in sorted(pathlib.Path("out").glob("*")) if code == 0 else []:
        t.add(f, f.name)
print("CODE", code)
'''


def colab(*words, **more):
    return subprocess.run(["colab", *map(str, words)], stdin=subprocess.DEVNULL, **more)


def nameless(info):
    info.uid = info.gid = 0
    info.uname = info.gname = ""
    return info


if len(sys.argv) < 2:
    raise SystemExit(__doc__)
out, want = pathlib.Path(sys.argv[1]), sys.argv[2:]
if colab("sessions", capture_output=True).returncode:
    raise SystemExit("colab is not signed in: run `colab sessions` in a terminal once")
out.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory() as tmp:
    tmp = pathlib.Path(tmp)
    with tarfile.open(tmp / "city.tar", "w") as t:
        for f in [*HERE.glob("*.py"), *(HERE / "shaders").glob("*.*")]:
            t.add(f, f.relative_to(HERE), filter=nameless)
    (tmp / "there.py").write_text(THERE % json.dumps(want))
    if colab("new", "-s", SESSION, "--gpu", "T4").returncode:
        raise SystemExit("no session on Colab")
    try:
        colab("upload", "-s", SESSION, tmp / "city.tar", "/content/city.tar", check=True)
        colab("exec", "-s", SESSION, "--timeout", "0", "-f", tmp / "there.py", check=True)
        colab("download", "-s", SESSION, "/content/out.tar", tmp / "out.tar", check=True)
    finally:
        colab("stop", "-s", SESSION)
    with tarfile.open(tmp / "out.tar") as t:
        names = t.getnames()
        t.extractall(out, filter="data")
    print("\n".join(str(out / n) for n in names) or "nothing came back")
