#!/usr/bin/env python3
"""One case of os/test/disk-check.sh, in its container: starts the virtual computers and compares the disks. /work is build/iso-disks"""
import json, os, pathlib, re, shutil, socket, subprocess, sys, time

WORK, MIB = pathlib.Path("/work"), 1 << 20
CASE = sys.argv[1]
OUT = WORK / ("" if CASE == "windows" else CASE)
FIRMWARE = "/usr/share/edk2/x64/OVMF_"
RESULT = []


def say(good, text):
    RESULT.append(good)
    print(f"{CASE:8} {'PASS' if good else 'FAIL'}  {text}", flush=True)


def new(name, gib):
    path = OUT / f"{name}.raw"
    with open(path, "wb") as disk:
        disk.truncate(gib << 30)
    return path


def copy(name, to=None):
    to = OUT / f"{to or name}.raw"
    subprocess.run(["cp", "--sparse=always", "--reflink=auto", WORK / f"{name}.raw", to], check=True)
    return to


def computer(disks, *more, memory=3000):
    line = ["qemu-system-x86_64", "-enable-kvm", "-cpu", "host", "-smp", "6", "-m", str(memory), "-display", "none", "-no-reboot", "-vga", "none", "-device", "VGA,xres=1280,yres=720",
            "-drive", f"if=pflash,format=raw,readonly=on,file={FIRMWARE}CODE.4m.fd", "-drive", f"if=pflash,format=raw,file={OUT}/vars.fd",
            "-monitor", f"unix:/tmp/mon,server,nowait", "-nic", "user,model=virtio-net-pci", "-device", "qemu-xhci"]
    for serial, path in disks.items():
        device = {"USB": "usb-storage,removable=on", "NVME": "nvme"}.get(serial, "virtio-blk-pci")
        line += ["-drive", f"if=none,id={serial},format=raw,file={path},discard=unmap" + (",readonly=on" if serial == "LIVE" else ""), "-device", f"{device},drive={serial},serial={serial}"]
    return line + list(more)


class Cut(Exception):
    pass


def live(what, disks, minutes=9, cut=None):
    if not (OUT / "vars.fd").exists():
        shutil.copy(FIRMWARE + "VARS.4m.fd", OUT / "vars.fd")
    inside = "mkdir -p /out /img /repo; mount -t 9p -o trans=virtio,version=9p2000.L out /out; mount -t 9p -o trans=virtio,version=9p2000.L,ro,msize=512000 img /img; mount -t 9p -o trans=virtio,version=9p2000.L,ro repo /repo; exec python3 /repo/os/test/disk-inside.py " + what
    share = lambda tag, path, ro="": ["-virtfs", f"local,path={path},mount_tag={tag},security_model=none{ro}"]
    line = computer({"LIVE": WORK / "root.sfs", **disks}, *share("out", OUT), *share("img", WORK, ",readonly=on"), *share("repo", "/repo", ",readonly=on"),
                    "-serial", f"file:{OUT}/{what}.serial", "-kernel", str(WORK / "vmlinuz"), "-initrd", str(WORK / "initrd"),
                    "-append", f'root=/dev/disk/by-id/virtio-LIVE rootfstype=squashfs rw systemd.volatile=overlay rd.systemd.show_status=1 muda.live console=ttyS0 systemd.run="/usr/bin/bash -c \'{inside}\'" systemd.run_success_action=poweroff systemd.run_failure_action=poweroff')
    for old in (f"{what}.ok", f"{what}.failed"):
        (OUT / old).unlink(missing_ok=True)
    began = time.time()
    if cut:
        work = subprocess.Popen(line)
        while work.poll() is None and time.time() - began < minutes * 60:
            time.sleep(.002)
            if cut(began):
                work.kill()
                work.wait()
                raise Cut
        work.kill()
    else:
        subprocess.run(line, timeout=minutes * 60, check=True)
    if not (OUT / f"{what}.ok").exists():
        failed = OUT / f"{what}.failed"
        sys.exit(f"{what}: " + (failed.read_text() if failed.exists() else (OUT / f"{what}.serial").read_text(errors='replace')[-1500:]))
    return time.time() - began


def monitor(text):
    with socket.socket(socket.AF_UNIX) as s:
        s.connect("/tmp/mon")
        s.sendall(text.encode() + b"\n")
        time.sleep(.3)


def picture(name):
    monitor("screendump /tmp/s.ppm")
    time.sleep(.3)
    subprocess.run(["magick", "/tmp/s.ppm", OUT / f"{name}.png"], check=True)


def keys(text):
    for letter in text:
        monitor("sendkey " + {" ": "spc", "\n": "ret"}.get(letter, letter))


def cut_off(disks, wait):
    """The power goes while Windows is made smaller, some time after the first bytes really reach the disk"""
    def now(began):
        if not (OUT / "moving").exists():
            return False
        if not started:
            started.append(os.stat(disks["WIN"]).st_mtime_ns)
        return os.stat(disks["WIN"]).st_mtime_ns != started[0] and time.sleep(wait) is None

    started = []
    (OUT / "moving").unlink(missing_ok=True)
    try:
        live("power", disks, minutes=3, cut=now)
    except Cut:
        return "MOVED" not in (OUT / "power.serial").read_text(errors="replace")
    return False


def results(name):
    for line in (OUT / name).read_text().splitlines():
        if line.startswith(("ok ", "WRONG ")):
            say(line.startswith("ok"), line.split(None, 1)[1])


def tables(one, two):
    out = []
    for path in (one, two):
        parts = json.loads(subprocess.run(["sfdisk", "--json", path], capture_output=True, check=True).stdout)["partitiontable"].get("partitions", [])
        out.append({p["uuid"]: (p["start"], p["size"], p["type"], p.get("name", "")) for p in parts})
    return out


def start(disks, password=None, shot=(), before=""):
    """Starts what was installed, as the owner would. Gives its report"""
    serial = OUT / "start.serial"
    serial.unlink(missing_ok=True)
    began = time.time()
    qemu = subprocess.Popen(computer(disks, "-serial", f"file:{serial}"))
    typed = False
    try:
        while qemu.poll() is None and time.time() - began < 120:
            time.sleep(1)
            now = time.time() - began
            for name, when in shot:
                if now >= when and not (OUT / f"{name}.png").exists():
                    picture(name)
            if password and not typed and now > 24:
                typed = True
                keys(password + "\n")
    finally:
        if qemu.poll() is None:
            picture("stuck")
            qemu.kill()
    return serial.read_text(errors="replace") if serial.exists() else ""


def filled(path):
    """[(start, end)] of the parts of a file that are not holes"""
    parts, size = [], os.path.getsize(path)
    with open(path, "rb") as f:
        at = 0
        while at < size:
            try:
                begin = os.lseek(f.fileno(), at, os.SEEK_DATA)
            except OSError:
                break
            at = os.lseek(f.fileno(), begin, os.SEEK_HOLE)
            parts.append((begin, at))
    return parts


def differences(one, two):
    """[(start, end)] in steps of 512 bytes where two disks differ"""
    found = []
    assert os.path.getsize(one) == os.path.getsize(two)
    with open(one, "rb") as a, open(two, "rb") as b:
        done = 0
        for begin, end in sorted(filled(one) + filled(two)):
            at = max(begin, done)
            while at < end:
                a.seek(at), b.seek(at)
                x, y = a.read(MIB), b.read(MIB)
                if x != y:
                    for i in range(0, len(x), 512):
                        if x[i:i + 512] != y[i:i + 512]:
                            if found and found[-1][1] == at + i:
                                found[-1][1] = at + i + 512
                            else:
                                found.append([at + i, at + i + 512])
                at += len(x)
            done = max(done, end)
    return found


def files(image, start):
    """{ name: bytes } of the EFI partition"""
    import hashlib, tempfile
    with tempfile.TemporaryDirectory() as t:
        subprocess.run(["mcopy", "-s", "-Q", "-i", f"{image}@@{start}", "::/", t], check=True)
        return {str(p.relative_to(t)): hashlib.sha256(p.read_bytes()).hexdigest() for p in pathlib.Path(t).rglob("*") if p.is_file()}


def same(one, two, text):
    found = differences(one, two)
    say(not found, f"{text}: {'every byte is the same' if not found else f'{len(found)} places differ, first {found[0]}'}")


def installed():
    text = (OUT / f"{CASE}.run.txt").read_text()
    say("ended with 0" in text, "installed, " + text.strip().splitlines()[-1])


def reported(text, **wants):
    for name, want in wants.items():
        say(bool(re.search(want, text, re.M)), f"started: {name.replace('_', ' ')}")
    failed = text.partition("== failed")[2].partition("== files")[0].strip()
    say("== end" in text and not failed, f"started: no service failed {failed}")


def main():
    if CASE == "windows":
        live("windows", {"WIN": new("win", 120), "OLD": new("old", 100), "MIX": new("mix", 80)})
        return
    shutil.rmtree(OUT, ignore_errors=True)
    OUT.mkdir()
    if CASE == "refused":
        disks = {"WIN": copy("win"), "OLD": copy("old"), "CHG": new("chg", 80), "USB": new("usb", 80)}
        live("refused", disks)
        for line in (OUT / "refused.txt").read_text().splitlines():
            say(line.startswith("ok"), line.split(None, 1)[1])
        text = (OUT / "broken.txt").read_text()
        say("ended with 1" in text and '"changed": false' in text, "image breaks while it is copied: " + text.strip().splitlines()[-2])
        part = json.loads((OUT / "broken.plan.json").read_text())["system"]
        out = [d for d in differences(WORK / "win.raw", disks["WIN"]) if d[0] < part["start"] or d[1] > part["start"] + part["size"]]
        say(not out, f"the Windows disk after that, with its table: {'every byte outside the free space is the same' if not out else out[:5]}")
        same(WORK / "old.raw", disks["OLD"], "the other disk")
    elif CASE == "empty":
        disks = {"NEW": new("new", 80), "OLD": copy("old")}
        live(CASE, disks)
        installed()
        same(WORK / "old.raw", disks["OLD"], "second disk, not chosen")
        text = start(disks, shot=(("asks", 22),), password="disk pass 2")
        reported(text, system_on_the_locked_disk=r"^/ /dev/mapper/muda-root\[/@\] btrfs", zram_before_the_swap_file=r"^/dev/zram0.*\s100$[\s\S]*?^/swap/swapfile.*\s10$|^/swap/swapfile.*\s10$[\s\S]*?^/dev/zram0.*\s100$", argon2id="argon2id", first_start_asks_what_is_missing=r'"answered": \["keyboard", "language", "you"\]', first_restore_point="As new")
        same(WORK / "old.raw", disks["OLD"], "second disk after the start")
    elif CASE == "beside":
        disks = {"WIN": copy("win")}
        live(CASE, disks)
        installed()
        plan = json.loads((OUT / "beside.plan.json").read_text())["system"]
        first, size = plan["start"], os.path.getsize(disks["WIN"])
        ours, efi = (first, first + plan["size"]), (MIB, 101 * MIB)
        allowed = {"our part": ours, "EFI partition": efi, "table": (0, 34 * 512), "second table": (size - 33 * 512, size)}
        found, outside = {}, []
        for a, b in differences(WORK / "win.raw", disks["WIN"]):
            where = next((n for n, (x, y) in allowed.items() if x <= a and b <= y), None)
            found[where] = found.get(where, 0) + b - a
            outside += [] if where else [(a, b)]
        say(not outside, f"all bytes outside are the same; changed: {found}" if not outside else f"OUTSIDE CHANGED {outside[:5]}")
        table = [json.loads(subprocess.run(["sfdisk", "--json", p], capture_output=True, check=True).stdout)["partitiontable"] for p in (WORK / "win.raw", disks["WIN"])]
        strip = lambda t: [{k: v for k, v in p.items() if k != "node"} for p in t["partitions"]]
        say(all(p in strip(table[1]) for p in strip(table[0])) and len(table[1]["partitions"]) == len(table[0]["partitions"]) + 2 and table[0]["id"] == table[1]["id"], "the four partitions of Windows are the same in the table, two are new")
        old, now = files(WORK / "win.raw", MIB), files(disks["WIN"], MIB)
        say(all(now.get(n) == h for n, h in old.items()), f"EFI partition: {len(old)} old files are the same, new: {sorted(set(now) - set(old))}")
        reported(start(disks, shot=(("menu", 8),), password="disk pass 2"), system_on_the_locked_disk=r"^/ /dev/mapper/muda-root\[/@\] btrfs")
        found = [d for d in differences(WORK / "win.raw", disks["WIN"]) if not any(x <= d[0] and d[1] <= y for x, y in allowed.values())]
        say(not found, "after the start of Muda too: all bytes outside are the same")
    elif CASE == "second":
        disks = {"NVME": new("new", 80), "OLD": copy("old")}
        live(CASE, disks)
        installed()
        # The password is "disk zass 2" on a German keyboard, where the key of the American Y is a Z
        reported(start(disks, password="disk yass 2"), system_on_the_locked_disk=r"^/ /dev/mapper/muda-root\[/@\] btrfs", time_of_Berlin=r"^== clock CET", language_and_keyboard=r"(?s)== booted \S+ \S+ de_DE.UTF-8.*^KEYMAP=de", projects_open_by_themselves=r"^/data/projects /dev/mapper/muda-data\[/projects\] btrfs",
                 extra_memory_there=r"^/data/memory/swapfile.*\s10$", both_locked=r"(?s)muda-root.*muda-data|muda-data.*muda-root")
        disks.pop("OLD")
        reported(start(disks, password="disk yass 2"), without_the_second_disk_it_starts_too="== booted")
    elif CASE == "asks":
        disks = {"NEW": new("new", 80), "OLD": copy("old")}
        live(CASE, disks)
        installed()
        text = start(disks)
        reported(text, starts_without_a_question="== booted", system_open=r"^/ /dev/vd\S+\[/@\] btrfs", second_disk_still_closed=r"crypto_LUKS\s*$", swap_file_with_a_random_key=r"^/dev/dm-\d.*\s10$")
        reported(text, first_start_asks_nothing_again=r'"wanted": true, "answered": \["keyboard", "language", "network", "programs", "you"\]', connection_only_for_root=r"^network root 600 .*Home", its_file_belongs_to_the_user=r"^first alex")
        closed, _, opened = text.partition("== opened by its password")
        say(not re.search(r"^/data/projects /dev", closed, re.M), "started: projects are not open")
        reported(opened, only_the_first_user_can_ask="nobody: PermissionError", a_wrong_password_is_said="wrong: wrong", the_right_one_opens="right: open")
        say(all(f"/data/{p} /dev/mapper/muda-data[/{p}]" in opened for p in ("projects", "machines")), "muda-data.target: with the password its places are there")
    elif CASE == "steps":
        disks = {"NEW": new("new", 80), "MIX": copy("mix")}
        live(CASE, disks)
        installed()
        gib, first = 1 << 30, MIB
        named = [(0, 34 * 512), (80 * gib - 33 * 512, 80 * gib), (first, first + 40 * gib), (first + 41 * gib, first + 53 * gib), (first + 54 * gib, first + 60 * gib), (first + 60 * gib, first + 66 * gib)]
        outside = lambda: [d for d in differences(WORK / "mix.raw", disks["MIX"]) if not any(a <= d[0] and d[1] <= b for a, b in named)]
        found = outside()
        say(not found, "every byte of what no step named is the same" if not found else f"OUTSIDE CHANGED {found[:5]}")
        old, now = tables(WORK / "mix.raw", disks["MIX"])
        by = {v[3]: k for k, v in old.items()}
        size = lambda n: now.get(by[n], (0, 0))[1] * 512 // gib
        say(by["delete"] not in now, "delete: the partition is gone")
        for name, want in (("shrink-ext4", 9), ("shrink-btrfs", 9), ("grow-ext4", 8), ("grow-ntfs", 5), ("grow-btrfs", 6)):
            say(size(name) == want and now[by[name]][0] == old[by[name]][0], f"resize: {name} has {size(name)} GiB and begins where it did")
        say(now[by["name"]][3] == "My things" and now[by["name"]][:3] == old[by["name"]][:3], "name: only the name is another")
        say(now[by["stays"]] == old[by["stays"]] and len(now) == len(old), "make: one new, the others are the same")
        live("steps_after", disks)
        results("steps_after.txt")
        text = (OUT / "steps_after.txt").read_text()
        say(bool(re.search(r"6\s+\d+ exfat\s+Stick", text)), "format: exFAT with its name")
        text = start(disks, password="disk pass 2")
        reported(text, system_on_the_locked_disk=r"^/ /dev/mapper/muda-root\[/@\] btrfs", home_opens_by_itself=r"^/home /dev/mapper/muda-home ext4", projects_kept=r"^/data/projects /dev/\S+ btrfs", locked_swap=r"^/dev/dm-\d.*\s10$")
        found = outside()
        say(not found, "after the start too: every byte of what no step named is the same")
    elif CASE == "room":
        disks = {"WIN": copy("win")}
        live(CASE, disks)
        installed()
        gib = 1 << 30
        size, part = 120 * gib, 117 * MIB
        named = [(0, 34 * 512), (size - 33 * 512, size), (MIB, 101 * MIB), (part, size - 600 * MIB)]
        found = [d for d in differences(WORK / "win.raw", disks["WIN"]) if not any(a <= d[0] and d[1] <= b for a, b in named)]
        say(not found, "reserved and recovery partition: every byte is the same" if not found else f"OUTSIDE CHANGED {found[:5]}")
        old, now = tables(WORK / "win.raw", disks["WIN"])
        say(sorted(now[k] == old[k] for k in old) == [False, True, True, True] and len(now) == len(old) + 2, "table: only Windows is another, and two are new")
        live("room_after", disks)
        results("room_after.txt")
        reported(start(disks, shot=(("menu", 8),), password="disk pass 2"), system_on_the_locked_disk=r"^/ /dev/mapper/muda-root\[/@\] btrfs")
    elif CASE == "again":
        disks = {"WIN": copy("win"), "MIX": copy("mix"), "NEW": new("new", 80)}
        live(CASE, disks, minutes=15)
        results("again.txt")
        installed()
        live("room_after", {"WIN": disks["WIN"]})
        results("room_after.txt")
        reported(start({"WIN": disks["WIN"]}, password="disk pass 2"), system_on_the_locked_disk=r"^/ /dev/mapper/muda-root\[/@\] btrfs")
        for wait in (0, .1, .3):
            disks = {"WIN": copy("win")}
            serial = OUT / "again_cut.serial"
            serial.unlink(missing_ok=True)
            try:
                live("again_cut", disks, minutes=5, cut=lambda _: serial.exists() and "TAKING" in serial.read_text(errors="replace") and time.sleep(wait) is None)
                say(False, "the power was not cut")
            except Cut:
                say(True, f"power lost {wait} s after it began to take its partitions away" + (" (it had ended)" if "TAKEN" in serial.read_text(errors="replace") else ""))
            live("again_after", disks)
            results("again_after.txt")
    elif CASE == "advanced":
        disks = {"WIN": copy("win"), "MIX": copy("mix"), "NEW": new("new", 80)}
        live("advanced_refused", disks)
        results("refused2.txt")
        same(WORK / "win.raw", disks["WIN"], "the Windows disk after that")
        same(WORK / "mix.raw", disks["MIX"], "the disk with many partitions")
        live("asleep", {"WIN": disks["WIN"]})
        results("asleep.txt")
        live("torn", {"MIX": disks["MIX"]})
        results("torn.txt")
    elif CASE == "power":
        for wait in (0, 4, 8, 12, 16, 20):
            disks = {"WIN": copy("win")}
            during = cut_off(disks, wait)
            moved = sum(b - a for a, b in differences(WORK / "win.raw", disks["WIN"]))
            live("after_power", disks)
            text = (OUT / "after.txt").read_text().strip()
            part = 117 * MIB, 117 * MIB + (20 << 30)
            outside = [d for d in differences(WORK / "win.raw", disks["WIN"]) if d[0] < part[0] or d[1] > part[1]]
            if "partition 8 GiB" in text:  # over already, and the next steps make partitions behind it
                say("all files read the same" in text, f"power lost {wait} s after the first bytes were written, the resize was done: {text}")
                continue
            say(not outside and moved > 0, f"power lost {wait} s after the first bytes were written: nothing outside Windows changed, also not the table. Inside ({'during' if during else 'after'} the resize, {moved // 1024} KB other): {text}")
    for raw in OUT.glob("*.raw"):
        if all(RESULT):
            raw.unlink()


main()
sys.exit(not all(RESULT))
