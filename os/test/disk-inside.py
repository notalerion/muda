#!/usr/bin/env python3
"""Runs in the virtual computer of os/test/disk-check.sh, as root. usage: disk-inside.py WHAT
windows: makes the made-up disks. Any other: that case. Writes to /out, a folder of the test."""
import json, os, pathlib, subprocess, sys, time

OUT, TOOL = pathlib.Path("/out"), "/repo/os/installer/muda-install"
DISK = {pathlib.Path(p).read_text().strip(): "/dev/" + p.split("/")[3] for p in map(str, pathlib.Path("/sys/block").glob("vd*/serial"))}
SECRET = {"password": "sign in 1", "disk": "disk pass 2", "recovery": "cbdefghi-" * 7 + "cbdefghi"}


def sh(line, **kw):
    return subprocess.run(["bash", "-ec", line], check=True, text=True, **kw)


def tool(*args, send=None):
    done = subprocess.run([TOOL, *args], input=send, capture_output=True, text=True)
    return done.returncode, done.stdout, done.stderr


def windows():
    sfdisk = lambda disk, text: subprocess.run(["sfdisk", "-q", disk], input=text, text=True, check=True)
    m = 2048
    d = DISK["WIN"]
    sfdisk(d, f"""label: gpt
start={m}, size={100*m}, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, name="EFI system partition"
start={101*m}, size={16*m}, type=E3C9E316-0B5C-4DB8-817D-F92DF00215AE, name="Microsoft reserved partition"
start={117*m}, size={20*1024*m}, type=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7, name="Basic data partition"
start={(120*1024-600)*m}, size={500*m}, type=DE94BBA4-06D1-4D40-A16A-BFD50179D6AC, attrs="RequiredPartition"
""")
    sh(f"udevadm settle; mkfs.fat -F32 -n SYSTEM {d}1; dd if=/dev/urandom of={d}2 bs=1M count=16 status=none; mkfs.ntfs -Q -L Windows {d}3 >/dev/null; mkfs.ntfs -Q {d}4 >/dev/null")
    sh(f"""mkdir -p /a /b; mount {d}1 /a; mkdir -p /a/EFI/Microsoft/Boot /a/EFI/BOOT; dd if=/dev/urandom of=/a/EFI/Microsoft/Boot/BCD bs=1M count=20 status=none
grub-mkstandalone -O x86_64-efi -o /a/EFI/Microsoft/Boot/bootmgfw.efi boot/grub/grub.cfg=<(echo 'insmod part_gpt; terminal_output console; echo THIS IS THE MADE-UP WINDOWS; sleep 999') 2>/dev/null
cp /a/EFI/Microsoft/Boot/bootmgfw.efi /a/EFI/BOOT/BOOTX64.EFI; umount /a
mount -t ntfs3 {d}3 /b; mkdir -p /b/Windows /b/Users/me; for i in $(seq 8); do dd if=/dev/urandom of=/b/Users/me/photo$i bs=1M count=40 status=none; done
fallocate -l 9G /b/fill; fallocate -l 7G /b/fill2; for i in $(seq 9 20); do dd if=/dev/urandom of=/b/Users/me/photo$i bs=1M count=40 status=none; done
for i in $(seq 1500); do head -c $((i*7)) /dev/urandom > /b/Users/me/small$i; done; rm /b/fill /b/fill2; cd /b; find . -type f -print0 | xargs -0 sha256sum > /out/win.sha; cd /; umount /b
dd if=/dev/urandom of={d} bs=1M seek={21*1024} count=8 status=none; dd if=/dev/urandom of={d} bs=1M seek={118*1024} count=8 status=none""")  # old rests in the free space, before and after our part
    d = DISK["OLD"]
    sfdisk(d, f'label: gpt\nstart={m}, size={30*1024*m}, type=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7, name="Data"\n')
    sh(f"udevadm settle; mkfs.ntfs -Q -L Photos {d}1 >/dev/null; mount -t ntfs-3g {d}1 /b; dd if=/dev/urandom of=/b/all bs=1M count=100 status=none; umount /b; sync")
    mixed()


def mixed():
    """A disk of somebody who does it by hand: every kind of partition the advanced way can change"""
    g, d = 1024 * 2048, DISK["MIX"]
    linux, data = "0FC63DAF-8483-4772-8E79-3D69D8477DE4", "EBD0A0A2-B9E5-4433-87C0-68B6B72699C7"
    at, rows = 2048, []
    for name, size, kind in (("shrink-ext4", 20, linux), ("shrink-btrfs", 20, linux), ("stays", 1, linux), ("grow-ext4", 5, linux), ("delete", 5, data), ("format", 2, data), ("name", 1, data), ("grow-ntfs", 2, data), (None, 4, 0), ("grow-btrfs", 2, linux)):
        if name:
            rows.append(f'start={at}, size={size * g}, type={kind}, name="{name}"')
        at += size * g
    subprocess.run(["sfdisk", "-q", d], input="label: gpt\n" + "\n".join(rows) + "\n", text=True, check=True)
    sh(f"""udevadm settle; mkfs.ext4 -q -L Music {d}1; mkfs.btrfs -q -L Work {d}2; dd if=/dev/urandom of={d}3 bs=1M count=64 status=none; mkfs.ext4 -q {d}4
for i in 5 6 7 8; do mkfs.ntfs -Q -L old$i {d}$i >/dev/null; done; mkfs.btrfs -q {d}9; rm -f /out/mix.sha
for i in 1 2 4 5 6 7 8 9; do mount {d}$i /b 2>/dev/null || mount -t ntfs-3g {d}$i /b; mkdir /b/dir; case $i in 1|2) fallocate -l 12G /b/fill;; esac
for f in 1 2 3; do dd if=/dev/urandom of=/b/dir/file$f bs=1M count=30 status=none; done; rm -f /b/fill; sync; [ $i != 2 ] || btrfs balance start -dusage=0 /b >/dev/null; (cd /b; sha256sum dir/* | sed "s/ dir/ $i\\/dir/") >> /out/mix.sha; umount /b; done; sync""")


def steps_plan(steps, mounts, **more):
    """Asks muda-install what the steps do, as the window does, and makes the plan of it"""
    pathlib.Path("/run/ask.json").write_text(json.dumps({"steps": steps, "mounts": mounts} if not isinstance(steps, dict) else steps))
    code, out, err = tool("steps", "/run/ask.json")
    told = json.loads(out)
    assert code == 0 and told["ok"] and not told["missing"], out[-1500:] + err
    names, seen = {s["disk"] for s in told["steps"]} | {m["disk"] for m in told["mounts"]}, disks()
    return {"format": 1, "system": {"mode": "custom"}, "steps": told["steps"], "mounts": told["mounts"], "erase": told["erase"], "disks": [{k: seen[n][k] for k in ("serial", "size", "table")} for n in sorted(names)],
            "copy": True, "ownPassword": True, "name": "Alex", "language": "en_US.UTF-8", "keyboard": "us", **more}


def by_hand():
    """[steps], [mounts]: the system on NEW, everything else on MIX"""
    labels = {p["number"]: p for p in disks()["MIX"]["partitions"]}
    gib, mib = 1 << 30, 1 << 20
    ref = lambda n: labels[n]["part"]
    new = lambda n, start, size, fs, label="", lock=False, disk="NEW": [{"do": "make", "disk": disk, "start": start, "size": size, "as": f"new{n}"}, {"do": "format", "disk": disk, "part": f"new{n}", "fs": fs, "label": label, "lock": lock}]
    # In the order somebody clicks, not in the order they have to be done
    steps = [{"do": "table", "disk": "NEW"}, *new(1, mib, gib, "fat32"), *new(2, mib + gib, 2 * gib, "ext4"), *new(3, mib + 3 * gib, 40 * gib, "btrfs", "system", True), *new(4, mib + 43 * gib, 4 * gib, "swap", "", True),
             {"do": "format", "disk": "MIX", "part": ref(6), "fs": "exfat", "label": "Stick", "lock": False}, {"do": "name", "disk": "MIX", "part": ref(7), "name": "My things"},
             {"do": "delete", "disk": "MIX", "part": ref(5)}, {"do": "resize", "disk": "MIX", "part": ref(4), "size": 8 * gib},
             {"do": "resize", "disk": "MIX", "part": ref(1), "size": 9 * gib}, {"do": "resize", "disk": "MIX", "part": ref(2), "size": 9 * gib},
             {"do": "resize", "disk": "MIX", "part": ref(8), "size": 5 * gib}, {"do": "resize", "disk": "MIX", "part": ref(9), "size": 6 * gib},
             *new(5, labels[1]["start"] + 9 * gib, 11 * gib, "ext4", "home", True, "MIX")]
    at = lambda disk, part, where: {"disk": disk, "part": part, "at": where}
    return steps, [at("NEW", "new1", "/efi"), at("NEW", "new2", "/boot"), at("NEW", "new3", "/"), at("NEW", "new4", "swap"), at("MIX", "new5", "/home"), at("MIX", ref(2), "/data/projects")]


def files_same(device, sums, folder="", kind=""):
    """The files from before, read again from the partition"""
    sh(f"mkdir -p /c/{folder or 'x'}")
    where = f"/c/{folder or 'x'}"
    if subprocess.run(["mount", "-o", "ro", device, where], capture_output=True).returncode:
        sh(f"mount -t ntfs-3g -o ro {device} {where}")
    done = subprocess.run(["bash", "-c", f"cd {'/c' if folder else where}; {'grep  ' + chr(39) + ' ' + folder + '/' + chr(39) + ' ' + sums if folder else 'cat ' + sums} | sha256sum -c --quiet 2>&1 | tail -3; exit ${{PIPESTATUS[1]}}"], capture_output=True, text=True)
    sh(f"umount {where}")
    return done.returncode == 0, done.stdout.strip()


def advanced_refused():
    """What the advanced way does not do. Nothing may be written"""
    results = []

    def no(what, steps, want, mounts=()):
        pathlib.Path("/run/ask.json").write_text(json.dumps({"steps": steps, "mounts": list(mounts)}))
        code, out, err = tool("steps", "/run/ask.json")
        told = json.loads(out) if out.strip().startswith("{") else {}
        text = told.get("why") or " / ".join(told.get("missing", [])) or out[-200:]
        results.append(("ok   " if want in text and "Traceback" not in err else "WRONG ") + f"{what}: {text} {err[-300:]}")

    seen = disks()
    win = {p["number"]: p["part"] for p in seen["WIN"]["partitions"]}
    mix = {p["number"]: p for p in seen["MIX"]["partitions"]}
    small = lambda size: [{"do": "resize", "disk": "WIN", "part": win[3], "size": size << 30}]
    code, out, err = tool("room", "WIN", win[3]["id"])
    results.append(("ok   " if code == 0 and not json.loads(out)["why"] and json.loads(out)["min"] < 3 << 30 else "WRONG ") + "room in Windows: " + out.strip() + err[-300:])
    def warned(what, steps, want):
        pathlib.Path("/run/ask.json").write_text(json.dumps({"steps": steps}))
        told = json.loads(tool("steps", "/run/ask.json")[1])
        mine = [w.split(",")[0] + " ... " + w[-29:] for w in told.get("warnings", ["none given"])]
        results.append(("ok   " if len(mine) == want else "WRONG ") + f"{what}: {mine}, stays on WIN: {next(d for d in told['disks'] if d['serial'] == 'WIN')['stays']}")

    warned("start files of Windows deleted", [{"do": "delete", "disk": "WIN", "part": win[1]}], 1)
    warned("start files and Windows deleted", [{"do": "delete", "disk": "WIN", "part": win[1]}, {"do": "delete", "disk": "WIN", "part": win[3]}], 0)
    warned("only made smaller", small(8), 0)
    no("smaller than the files", small(1), "cannot be smaller")
    no("larger than the space", [{"do": "resize", "disk": "MIX", "part": mix[2]["part"], "size": 21 << 30}], "not that much free space")
    no("make over a partition", [{"do": "make", "disk": "WIN", "start": 1 << 30, "size": 1 << 30, "as": "new1"}], "not free")
    no("EFI partition cannot be resized", [{"do": "resize", "disk": "WIN", "part": win[1], "size": 50 << 20}], "Only NTFS")
    no("a partition that is not that one", [{"do": "delete", "disk": "WIN", "part": {**win[3], "start": 5 << 20}}], "not on")
    no("lock on NTFS", [{"do": "format", "disk": "WIN", "part": win[3], "fs": "ntfs", "label": "", "lock": True}], "can be locked")
    no("unknown step", [{"do": "wipe", "disk": "WIN"}], "not known")
    no("disk without a table", [{"do": "make", "disk": "NEW", "start": 1 << 20, "size": 1 << 30, "as": "new1"}], "no partition table yet")
    no("nothing chosen for the system", [], "Choose a partition for the system")
    no("system on a partition that is not formatted", [], "has to be formatted as btrfs", [{"disk": "MIX", "part": mix[2]["part"], "at": "/"}])
    no("kernels locked or kept", [], "without a lock", [{"disk": "MIX", "part": mix[1]["part"], "at": "/boot"}])
    # Deleting what was only planned takes the plan back
    pathlib.Path("/run/ask.json").write_text(json.dumps({"steps": [{"do": "make", "disk": "WIN", "start": 30 << 30, "size": 1 << 30, "as": "new1"}, {"do": "delete", "disk": "WIN", "part": "new1"}]}))
    results.append(("ok   " if json.loads(tool("steps", "/run/ask.json")[1])["steps"] == [] else "WRONG ") + "deleting a new partition takes it off the list")
    # The button "Put Muda here", through stdin as the window does it
    gap = max(seen["WIN"]["gaps"], key=lambda g: g["size"])
    told = json.loads(tool("steps", "-", send=json.dumps({"steps": [{"do": "name", "disk": "WIN", "part": win[3], "name": "Old"}], "mounts": [], "muda": {"disk": "WIN", "start": gap["start"], "lock": True, "number": 4}}))[1])
    good = told["ok"] and not told["missing"] and not told["erase"] and {m["at"] for m in told["mounts"]} == {"/", "/boot", "/efi"} and all(gap["start"] <= s["start"] and s["start"] + s["size"] <= gap["start"] + gap["size"] for s in told["steps"] if s["do"] == "make")
    results.append(("ok   " if good else "WRONG ") + f"Put Muda here: {told.get('why') or [s['text'] for s in told['steps']]}")
    # The easy list and a list that was not confirmed
    p = steps_plan(*by_hand())
    for what, plan_, want in (("lost files not confirmed", {**p, "erase": ["NEW"]}, "not the ones that were confirmed"), ("steps in another order", {**p, "steps": [*p["steps"][:-2], p["steps"][-1], p["steps"][-2]]}, "order"), ("a disk is not named", {**p, "disks": p["disks"][1:]}, "does not name"),
                              ("disk changed", {**p, "disks": [{**d, "table": "0"} for d in p["disks"]]}, "has changed"), ("resize without a copy of the files", {**p, "copy": False}, "Make a copy"), ("both ways mixed", {**p, "lock": "all"}, "mixes")):
        pathlib.Path("/run/p.json").write_text(json.dumps(plan_))
        code, out, err = tool("check", "/run/p.json")
        results.append(("ok   " if code == 1 and want in out else "WRONG ") + what + ": " + (out + err).strip()[-300:])
    (OUT / "refused2.txt").write_text("\n".join(results) + "\n")


def asleep():
    """Windows that is hibernated, was not shut down well, or is locked: on copies, these are written"""
    results, d = [], DISK["WIN"]

    def why(what, want):
        MEMORY = pathlib.Path("/run/muda-room.json")
        MEMORY.unlink(missing_ok=True)
        ref = next(p for p in disks()["WIN"]["partitions"] if p["number"] == 3)
        code, out, err = tool("room", "WIN", ref["id"])
        results.append(("ok   " if want in json.loads(out)["why"] else "WRONG ") + what + ": " + out.strip() + err[-300:])

    sh(f"mkdir -p /b; mount -t ntfs-3g {d}3 /b; (printf HIBR; head -c 100000 /dev/urandom) > /b/hiberfil.sys; umount /b")
    why("hibernated", "only asleep")
    sh(f"mount -t ntfs-3g -o remove_hiberfile {d}3 /b; head -c 100000 /dev/zero > /b/hiberfil.sys; mkdir -p /b/Windows/System32; echo x > /b/Windows/System32/ntoskrnl.exe; umount /b")
    why("Windows keeps 30 GB", "not enough free space")
    import struct
    page = bytearray(4096)
    page[:4], page[16:26], page[48:64] = b"RSTR", struct.pack("<IIH", 4096, 4096, 48), struct.pack("<QHHHH", 9, 1, 0xFFFF, 0, 0)
    head = subprocess.run(["ntfscat", "-i", "2", d + "3"], capture_output=True, check=True).stdout
    pathlib.Path("/run/journal").write_bytes(bytes(page) * 2 + head[8192:])
    sh(f"ntfscp -f -i {d}3 /run/journal 2")
    why("not shut down well: the journal is in use", "was not shut down")
    page[62:64] = b"\2\0"
    pathlib.Path("/run/journal").write_bytes(bytes(page) * 2 + head[8192:])
    sh(f"ntfscp -f -i {d}3 /run/journal 2; rm /run/journal")
    why("shut down well: the journal is closed", "not enough free space")
    sh(f"echo y | ntfsresize -P -s 15G {d}3 >/dev/null")
    why("has to be checked", "chkdsk")
    sh(f"printf '\\353\\130\\220-FVE-FS-' | dd of={d}3 conv=notrunc status=none; udevadm settle")
    code, out, _ = tool("disks")
    found = next(p for x in json.loads(out) if x["serial"] == "WIN" for p in x["partitions"] if p["number"] == 3)
    results.append(("ok   " if found["cannot"]["resize"] else "WRONG ") + f"BitLocker head: {found['fs']!r}, {found['cannot']['resize']}")
    (OUT / "asleep.txt").write_text("\n".join(results) + "\n")


def smaller_windows():
    ref = next(p for p in disks()["WIN"]["partitions"] if p["number"] == 3)["part"]
    return {"room": {"disk": "WIN", "part": ref, "size": 8 << 30}, "lock": True}


def power():
    """Makes Windows smaller; the test cuts the power while the files are moved"""
    pathlib.Path("/run/p.json").write_text(json.dumps(steps_plan(smaller_windows(), None)))
    work = subprocess.Popen([TOOL, "run", "/run/p.json", "--image", "/run/half.sfs"], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, text=True)
    work.stdin.write(json.dumps(SECRET)); work.stdin.close()
    while work.poll() is None:
        for p in pathlib.Path("/proc").glob("[0-9]*/cmdline"):
            try:
                line = p.read_bytes()
            except OSError:
                continue
            if line.startswith(b"ntfsresize") and b"-s" in line and b"--no-action" not in line:
                (OUT / "moving").touch()
                sh("echo MOVING > /dev/ttyS0")
                work.wait()
                sh("echo MOVED > /dev/ttyS0; sync")
                time.sleep(30)
                return


def fails(p, name, watch=False):
    """An installation whose image breaks while it is copied. watch: says on the serial line when it begins to take its partitions away"""
    pathlib.Path("/run/p.json").write_text(json.dumps(p))
    log = pathlib.Path("/run/muda-install/log")
    log.unlink(missing_ok=True)
    with open(OUT / f"{name}.txt", "w") as out:
        work = subprocess.Popen([TOOL, "run", "/run/p.json", "--image", "/run/half.sfs"], stdin=subprocess.PIPE, stdout=out, stderr=out, text=True)
        work.stdin.write(json.dumps(SECRET)); work.stdin.close()
        while watch and work.poll() is None:
            if log.exists() and "-- Taking away" in log.read_text(errors="replace"):
                sh("echo TAKING > /dev/ttyS0")
                break
            time.sleep(.005)
        code = work.wait()
    if log.exists():
        sh(f"cp {log} /out/{name}.log; chmod a+r /out/{name}.log")
    if watch:
        sh("echo TAKEN > /dev/ttyS0; sync")
        time.sleep(20)
    return code, (OUT / f"{name}.txt").read_text()


def again():
    """The advanced way fails after its partitions were made: only those go, and the next try works"""
    results = []
    say = lambda good, text: results.append(("ok   " if good else "WRONG ") + text)
    was = {n: [p["part"] for p in d["partitions"]] for n, d in disks().items()}
    code, out = fails(steps_plan(smaller_windows(), None), "again-room")
    told = json.loads(out.strip().splitlines()[-1])
    say(code == 2 and told["event"] == "error" and "smaller" in told["changes"].lower() and "new" not in told["changes"].lower(), f"told: {told['changes']}")
    say(len(told["undone"]) >= 4 and len(told["done"]) == 1, f"done {told['done']}, not done {len(told['undone'])}")
    seen = disks()
    now = [p["part"] for p in seen["WIN"]["partitions"]]
    say([p["id"] for p in now] == [p["id"] for p in was["WIN"]] and now[2]["size"] == 8 << 30 and [now[0], now[1], now[3]] == [was["WIN"][0], was["WIN"][1], was["WIN"][3]], "Windows is smaller, nothing else is another, no new partition stays")
    say(not seen["WIN"]["beside"], "the disk can be used again: " + (seen["WIN"]["beside"] or "free space beside Windows"))
    code, out = fails(steps_plan(*by_hand()), "again-steps")
    told = json.loads(out.strip().splitlines()[-1])
    seen = disks()
    now, old = [p["part"]["id"] for p in seen["MIX"]["partitions"]], [p["id"] for p in was["MIX"]]
    say(code == 2 and now == [i for n, i in enumerate(old, 1) if n != 5], "by hand: what was there stays, also the one that was formatted; only the deleted one is gone")
    say(not seen["NEW"]["partitions"] and not seen["NEW"]["why"] and not seen["MIX"]["why"], f"by hand: the new ones are gone. {told['changes']}")
    for name in ("again-room", "again-steps"):
        text = (OUT / f"{name}.log").read_text() + (OUT / f"{name}.txt").read_text()
        say("while putting back" not in text and not any(w in text for w in SECRET.values()), f"{name}: nothing went wrong while putting back, no password in the log")
    (OUT / "again.txt").write_text("\n".join(results) + "\n")
    code, _ = install(plan(disks(), "WIN"), "again")
    assert code == 0, "the second try did not work"


def again_cut():
    fails(steps_plan(smaller_windows(), None), "again-cut", watch=True)


def again_after():
    seen = disks()["WIN"]
    good, text = files_same(DISK["WIN"] + "3", "/img/win.sha")
    (OUT / "again_after.txt").write_text(("ok   " if good and not seen["why"] and len(seen["partitions"]) in (4, 5, 6) else "WRONG ") + f"files of Windows {'are the same' if good else 'DAMAGED ' + text}, {len(seen['partitions'])} partitions, disk usable: {seen['why'] or 'yes'}\n")


def after_power():
    d = DISK["WIN"]
    size = json.loads(subprocess.run(["sfdisk", "--json", d], capture_output=True, text=True, check=True).stdout)["partitiontable"]["partitions"][2]["size"] * 512
    good, text = files_same(d + "3", "/img/win.sha")
    info = subprocess.run(["ntfsresize", "--info", "-f", "-P", d + "3"], capture_output=True, text=True)
    (OUT / "after.txt").write_text(f"{'all files read the same,' if good else 'FILES DAMAGED,'} partition {size >> 30} GiB, its files end at {' '.join(l.split(':')[1].split('(')[1][:-1] for l in info.stdout.splitlines() if l.startswith('Current volume size')) or 'nowhere, NTFS CANNOT BE OPENED: ' + ' '.join(info.stderr.split())[:90]} {text}\n")


def torn():
    """sfdisk writes a table in several pieces. After each piece, as if the power went then: is the old or the new one readable?"""
    d, results = DISK["MIX"], []
    size = int(sh(f"blockdev --getsize64 {d}", capture_output=True).stdout)
    grab = lambda: [(at, os.pread(fd, n, at)) for at, n in ((0, 34 * 512), (size - 33 * 512, 33 * 512))]
    fd = os.open(d, os.O_RDWR | os.O_DSYNC)
    parts = lambda: subprocess.run(["sfdisk", "--json", d], capture_output=True, text=True)
    read = lambda: [(p["start"], p["size"], p["uuid"]) for p in json.loads(parts().stdout or '{"partitiontable":{}}')["partitiontable"].get("partitions", [])]
    for what, line in (("smaller", f"echo size=9G | strace -f -y -e trace=write,pwrite64,lseek -o /run/trace sfdisk -N 1 --no-reread --no-tell-kernel --wipe never {d}"), ("delete", f"strace -f -y -e trace=write,pwrite64,lseek -o /run/trace sfdisk --delete --no-reread --no-tell-kernel --wipe never {d} 5")):
        old, was = grab(), read()
        sh(line + " >/dev/null")
        new, now = grab(), read()
        pieces, at = [], 0
        for call in pathlib.Path("/run/trace").read_text().splitlines():
            if d not in call:
                continue
            if "lseek(" in call:
                at = int(call.rsplit("= ", 1)[1])
            elif "write(" in call:
                n = int(call.rsplit("= ", 1)[1])
                pieces.append((at, n)); at += n
        whole = {a: b for a, b in new}
        for at, data in old:
            os.pwrite(fd, data, at)
        states = []
        for at, n in pieces:
            base = 0 if at < 1 << 20 else size - 33 * 512
            os.pwrite(fd, whole[base][at - base:at - base + n], at)
            seen = read()
            states.append("old" if seen == was else "new" if seen == now else "OTHER")
        results.append(("ok   " if pieces and "OTHER" not in states and states[-1] == "new" else "WRONG ") + f"power lost while the table is written ({what}): {len(pieces)} pieces, readable after each: {', '.join(states)}")
    os.close(fd)
    (OUT / "torn.txt").write_text("\n".join(results) + "\n")



def disks():
    code, out, err = tool("disks")
    assert code == 0, out + err
    return {d["serial"]: d for d in json.loads(out)}


def plan(seen, disk, second=None, places=(), lock="all", **more):
    who = lambda s: {k: seen[s][k] for k in ("serial", "size", "table")}
    beside = disk == "WIN"
    system = {"disk": who(disk), "mode": "beside" if beside else "whole"}
    if beside:
        gap = max(seen[disk]["gaps"], key=lambda g: g["size"])
        system |= {"start": gap["start"] + (2 << 30), "size": 90 << 30}
    return {"format": 1, "system": system, "second": {"disk": who(second), "places": list(places)} if second else None, "erase": [s for s in (None if beside else disk, second) if s],
            "lock": lock, "ownPassword": lock != "none", "name": "Álex Test", "language": "es_ES.UTF-8", "keyboard": "us", "choices": ["office"], **more}


def install(p, name):
    (OUT / f"{name}.plan.json").write_text(json.dumps(p, indent=1))
    path = f"/run/{name}.json"
    pathlib.Path(path).write_text(json.dumps(p))
    code, out, err = tool("check", path)
    (OUT / f"{name}.check.txt").write_text(out + err)
    assert code == 0, out + err
    began = time.time()
    with open(OUT / f"{name}.now.txt", "w") as now:
        code = subprocess.run([TOOL, "run", path, "--image", "/img/root.sfs"], input=json.dumps(SECRET), stdout=now, stderr=now, text=True).returncode
    out, err = (OUT / f"{name}.now.txt").read_text(), ""
    (OUT / f"{name}.run.txt").write_text(out + err + f"\nended with {code} after {time.time() - began:.0f} s\n")
    sh(f"cp /run/muda-install/log /out/{name}.log; chmod a+r /out/{name}.log")
    for word in SECRET.values():
        assert word not in out + err + pathlib.Path("/run/muda-install/log").read_text(), "a password was written down"
    return code, out


def refused():
    """Bad plans. Nothing may be written: the test compares both disks afterwards"""
    results = []

    def no(what, p, *want, run=False):
        pathlib.Path("/run/p.json").write_text(json.dumps(p))
        code, out, err = tool("run", "/run/p.json", "--image", "/img/root.sfs", send=json.dumps(SECRET)) if run else tool("check", "/run/p.json")
        good = code == 1 and any(w in out for w in want) and "Traceback" not in err
        results.append(("ok   " if good else "WRONG ") + what + ": " + (out + err).strip().splitlines()[-1])

    seen = disks()
    (OUT / "refused.disks.json").write_text(json.dumps(seen, indent=1))
    good = plan(seen, "WIN")
    no("size of the disk is another", {**good, "system": {**good["system"], "disk": {**good["system"]["disk"], "size": 5}}}, "has changed")
    no("disk is gone", {**good, "system": {**good["system"], "disk": {**good["system"]["disk"], "serial": "X"}}}, "is not there")
    no("part lies over Windows", {**good, "system": {**good["system"], "start": 10 << 30}}, "something else")
    no("part reaches into the recovery", {**good, "system": {**good["system"], "size": 100 << 30}}, "something else")
    no("erase not confirmed", {**plan(seen, "OLD"), "erase": []}, "not the ones that were confirmed")
    no("erase names another disk", {**good, "erase": ["OLD"]}, "not the ones that were confirmed")
    no("second is the first", {**plan(seen, "OLD", "OLD", ["projects"]), "erase": ["OLD", "OLD"]}, "same as the first")
    no("unknown word", {**good, "force": True}, "unknown")
    no("games as a place", plan(seen, "OLD", "WIN", ["games"]), "does not exist")
    no("games as a choice", {**good, "choices": ["games"]}, "no programs called games")
    no("lock second without one", {**good, "lock": "second"}, "what to lock")
    no("plugged in from outside", plan(seen, "USB"), "plugged in from outside")
    no("second disk without a place", {**plan(seen, "OLD", "WIN"), "system": plan(seen, "OLD")["system"]}, "nothing goes on it")
    no("no serial number", {**good, "system": {"mode": "whole", "disk": {"serial": "", "size": 1, "table": ""}}}, "not there")
    sh(f"mkdir -p /m; mount -o ro -t ntfs3 {DISK['OLD']}1 /m")
    no("disk in use", plan(seen, "OLD"), "in use")
    sh("umount /m")
    pathlib.Path("/run/bad.sfs").write_bytes(b"x" * 1000); pathlib.Path("/run/bad.sfs.sha512").write_text("00  bad\n")
    pathlib.Path("/run/p.json").write_text(json.dumps(good))
    code, out, _ = tool("run", "/run/p.json", "--image", "/run/bad.sfs", send=json.dumps(SECRET))
    results.append(("ok   " if code == 1 and "damaged" in out else "WRONG ") + "damaged USB: " + out.strip().splitlines()[-1])
    os.rename("/run/muda-live", "/run/x"); code, out, _ = tool("disks"); os.rename("/run/x", "/run/muda-live")
    results.append(("ok   " if code == 1 and "live system" in out else "WRONG ") + "no marker: " + out.strip())
    # The real thing: another program makes a partition between the plan and the installation. CHG is a disk for that
    late = plan(seen, "CHG")
    subprocess.run(["sfdisk", "-q", DISK["CHG"]], input="label: gpt\nsize=1G\n", text=True, check=True)
    before = sh(f"sha256sum < <(head -c 100M {DISK['CHG']})", capture_output=True).stdout
    no("table changed since the plan", late, "has changed", run=True)
    after = sh(f"sha256sum < <(head -c 100M {DISK['CHG']})", capture_output=True).stdout
    results.append(("ok   " if before == after else "WRONG ") + "that disk is as it was")
    (OUT / "refused.txt").write_text("\n".join(results) + "\n")


def broken():
    """Beside Windows, and the image does not unpack: all must be as before, also the table"""
    sh("head -c 300M /img/root.sfs > /run/half.sfs; sha512sum /run/half.sfs > /run/half.sfs.sha512")
    text = json.dumps(plan(disks(), "WIN"))
    pathlib.Path("/run/p.json").write_text(text)
    (OUT / "broken.plan.json").write_text(text)
    code, out, err = tool("run", "/run/p.json", "--image", "/run/half.sfs", send=json.dumps(SECRET))
    (OUT / "broken.txt").write_text(out + err + f"ended with {code}\n")


def main(what):
    pathlib.Path("/run/muda-live").touch()
    sh("head -c 300M /img/root.sfs > /run/half.sfs; sha512sum /run/half.sfs > /run/half.sfs.sha512") if what in ("power", "again", "again_cut") else None
    if what == "windows":
        windows()
    elif what in ("advanced_refused", "asleep", "power", "after_power", "torn", "again", "again_cut", "again_after"):
        globals()[what]()
    elif what in ("steps", "room"):
        code, out = install(steps_plan(*by_hand()) if what == "steps" else steps_plan(smaller_windows(), None), what)
        assert code == 0, "the installation did not work: " + out[-1500:]
    elif what in ("steps_after", "room_after"):
        lines = []
        for n in (1, 2, 4, 7, 8, 9) if what == "steps_after" else (3,):
            good, text = files_same(DISK["MIX"] + str(n), "/img/mix.sha", str(n)) if what == "steps_after" else files_same(DISK["WIN"] + "3", "/img/win.sha")
            lines.append(f"{'ok   ' if good else 'WRONG '}files on partition {n} are the same {text}")
        lines.append(sh(f"lsblk -b -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL {DISK.get('MIX', '')} {DISK.get('WIN', '')}", capture_output=True).stdout)
        (OUT / f"{what}.txt").write_text("\n".join(lines))
    elif what == "refused":
        refused()
        broken()
    else:
        seen = disks()
        places = ["projects", "memory"]
        p = {"empty": lambda: plan(seen, "NEW"), "beside": lambda: plan(seen, "WIN"), "second": lambda: plan(seen, "NVME", "OLD", places, language="de_DE.UTF-8", keyboard="de", timezone="Europe/Berlin"),
             "asks": lambda: plan(seen, "NEW", "OLD", ["projects", "machines"], lock="second")}[what]()
        if what == "asks":  # a Wi-Fi of the live system, and no programs that need internet
            p["choices"] = []
            wifi = pathlib.Path("/etc/NetworkManager/system-connections/Home.nmconnection")
            wifi.write_text("[connection]\nid=Home\ntype=wifi\n[wifi]\nssid=Home\n")
            wifi.chmod(0o600)
        if what == "second":
            SECRET["disk"] = "disk zass 2"
        code, _ = install(p, what)
        assert code == 0, "the installation did not work"
    (OUT / f"{what}.ok").touch()


try:
    main(sys.argv[1])
except BaseException as problem:
    import traceback
    (OUT / f"{sys.argv[1]}.failed").write_text(traceback.format_exc())
sh("sync")
