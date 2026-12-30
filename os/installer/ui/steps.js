.pragma library

// Stands in for "muda-install steps" (docs/tasks/84): how the disks would look after the steps, and a sentence for each.
// run, play, smallest and lacks go when the real answers are there. Nothing is written anywhere.
// A click: { do, disk: serial, part: id or start: of a free space, size, fs, name, use, id }, or "usual" below

const MIB = 1048576, GIB = 1073741824;
const kinds = { btrfs: "btrfs", ext4: "ext4", exfat: "exFAT", ntfs: "NTFS", fat32: "FAT32", swap: "Swap" };
const uses = { "": "Not used", "/": "/", "/boot": "/boot", "/efi": "EFI", "/home": "/home", "/data/projects": "Projects", "/data/machines": "Virtual machines", "/data/backups": "Backups", swap: "Swap" };
const fits = { "/": ["btrfs"], "/boot": ["ext4"], "/efi": ["fat32"], swap: ["swap"] };

function whole(size) {
    return Math.floor(size / MIB) * MIB;
}

// Free spaces between the partitions
function holes(disk) {
    const found = [];
    let at = MIB;
    for (const p of [...disk.partitions].sort((a, b) => a.start - b.start).concat({ start: whole(disk.size) - MIB, size: 0 })) {
        const from = Math.ceil(at / MIB) * MIB;
        if (whole(p.start - from) >= 64 * MIB)
            found.push({ start: from, size: whole(p.start - from) });
        at = Math.max(at, p.start + p.size);
    }
    return found;
}

function smallest(part) {
    return part.used === null || part.used === undefined ? part.size : Math.ceil(Math.max(part.used * 1.25, part.used + (part.fs === "ntfs" ? 30e9 : 1e9)) / MIB) * MIB;
}

function called(part) {
    return part.label || part.what || kinds[part.fs] || "";
}

// "Put Muda here" and "Make room for me" are the same: in one free space what Muda needs, big as muda-install makes it
// for "Beside Windows". Click: { do: "usual", disk, start, lock, id: number of the first new part }
function flat(disks, clicks) {
    const out = [];
    for (const c of clicks) {
        if (c.do !== "usual") {
            out.push(c);
            continue;
        }
        const disk = run(disks, out).disks.find(d => d.serial === c.disk);
        const hole = disk ? holes(disk).find(h => h.start === c.start) : null;
        const efi = disk?.partitions.find(p => p.starts && p.size - p.used > 16 * MIB);
        const wanted = (efi ? [] : [["/efi", GIB, "fat32", "MUDA_EFI"]]).concat([["/boot", 4 * GIB, "ext4", "muda-boot"]]);
        wanted.push(["/", (hole?.size ?? 0) - wanted.reduce((sum, w) => sum + w[1], 0), "btrfs", "muda"]);
        if (efi)
            out.push({ do: "use", disk: c.disk, part: efi.id, use: "/efi" });
        let start = c.start, n = c.id;
        for (const [use, size, fs, name] of wanted) {
            const id = `new${n++}`;
            out.push({ do: "new", disk: c.disk, start, size: hole ? size : 1, fs, name, id }, { do: "use", disk: c.disk, part: id, use });
            if (use === "/" && c.lock)
                out.push({ do: "lock", disk: c.disk, part: id });
            start += size;
        }
    }
    return out;
}

// The disks after the clicks, or up to the one that is not possible, with the reason
function run(disks, clicks) {
    const now = JSON.parse(JSON.stringify(disks));
    let why = "", done = 0;
    for (const step of clicks) {
        const disk = now.find(d => d.serial === step.disk);
        const part = disk?.partitions.find(p => p.id === step.part);
        const hole = disk ? holes(disk).find(h => h.start === step.start) : null;
        if (!disk || step.part && !part || step.do === "new" && (!hole || hole.size < step.size))
            why = "The disks are not as they were. Undo the steps that do not fit any more";
        else if (step.do === "resize" && step.size < Math.min(part.size, smallest(part)))
            why = "It cannot get so small: there is no room for what is in it";
        else if (step.do === "resize" && step.size > part.size + (holes(disk).find(h => Math.abs(h.start - part.start - part.size) < MIB)?.size ?? 0))
            why = "There is not so much free space behind it";
        if (why)
            break;
        done++;
        if (step.do === "table")
            Object.assign(disk, { partitions: [], gpt: true, empty: true });
        else if (step.do === "delete")
            disk.partitions = disk.partitions.filter(p => p !== part);
        else if (step.do === "new") {
            disk.partitions.push({ id: step.id, start: step.start, size: step.size, fs: step.fs, label: step.name ?? "", what: "New part", used: 0, fresh: true, use: "", lock: false });
            disk.empty = false;
        } else if (step.do === "format")
            Object.assign(part, { fs: step.fs, what: "New part", label: "", used: 0, fresh: true, use: "", lock: false, cannot: {}, starts: false, windows: false });
        else if (step.do === "resize")
            part.size = step.size;
        else if (step.do === "name")
            part.label = step.name;
        else if (step.do === "use") {
            for (const d of now)
                for (const p of d.partitions)
                    if (step.use && p.use === step.use)
                        p.use = "";
            part.use = step.use;
        } else if (step.do === "lock")
            part.lock = !part.lock;
    }
    for (const disk of now) {
        disk.partitions.sort((a, b) => a.start - b.start);
        if (!clicks.some(s => s.disk === disk.serial))
            continue;
        disk.gaps = holes(disk);
        disk.windows = disk.partitions.some(p => p.windows);
        if (disk.gaps.some(g => g.size >= 60e9) && !disk.empty)
            disk.beside = "";
    }
    return { disks: now, done, why };
}

// Only what counts in the end: one sentence for each part, not for each click
function play(disks, clicks, human, content) {
    const all = flat(disks, clicks);
    const after = run(disks, all);
    const { steps, mounts } = request(disks, all.slice(0, after.done));
    const says = [];
    const same = (a, b) => (a?.id ?? a) === (b?.id ?? b);
    const disk = serial => disks.find(d => d.serial === serial);
    const who = step => {
        const part = disk(step.disk).partitions.find(p => p.id === step.part.id);
        return { name: called(part), size: human(part.size) };
    };
    const kind = f => kinds[f.fs] + (f.label ? ` “${f.label}”` : "");
    const say = (loses, ...text) => says.push({ loses, text });
    const extra = (step, f) => {
        const at = mounts.find(m => same(m.part, step.part));
        if (at)
            say(false, "%1 on %2 is used for %3", who(step), disk(step.disk).name, uses[at.at]);
        if (f?.lock)
            say(false, "%1 on %2 is locked with the password", who(step), disk(step.disk).name);
    };
    for (const step of steps) {
        const name = disk(step.disk).name;
        if (step.do === "table")
            say(!disk(step.disk).empty, disk(step.disk).empty ? "%1 gets a new, empty table" : "%1 is emptied, with everything on it. %2", name, content(disk(step.disk)));
        else if (step.do === "delete")
            say(true, "%1 on %2 is deleted, with everything in it", who(step), name);
        else if (step.do === "resize")
            say(false, "%1 on %2 becomes %3. What is in it stays", who(step), name, human(step.size));
        else if (step.do === "name")
            say(false, "%1 on %2 is called “%3”", who(step), name, step.name);
        else if (step.do === "make") {
            const f = steps.find(s => s.do === "format" && s.part === step.as);
            const at = mounts.find(m => m.part === step.as);
            say(false, "A new part of %1 is made on %2 with %3" + (at ? ", for %4" : "") + (f.lock ? ", locked" : ""), human(step.size), name, kind(f), at ? uses[at.at] : "");
        } else if (step.part.id) {
            say(true, "%1 on %2 is formatted with %3, everything in it is lost", who(step), name, kind(step));
            extra(step, step);
        }
    }
    for (const m of mounts)
        if (m.part.id && !steps.some(s => s.do === "format" && same(s.part, m.part)))
            extra(m);
    // The files that start Windows are gone and Windows is not
    const left = after.disks.reduce((list, d) => list.concat(d.partitions), []);
    if (disks.some(d => d.partitions.some(p => p.starts && !left.some(l => l.id === p.id && l.starts))))
        says.unshift(...after.disks.filter(d => d.partitions.some(p => p.windows)).map(d => ({ loses: true, first: true, text: ["Windows on %1 will not start any more", d.name] })));
    return { disks: after.disks, says, why: after.why };
}

// What a chosen way still lacks (`missing` of the real answer), or null
function lacks(disks) {
    const all = disks.reduce((sum, d) => sum.concat(d.partitions), []);
    const at = use => all.find(p => p.use === use);
    if (!at("/"))
        return ["Choose where Muda goes"];
    if (at("/").size < (at("swap") ? 30e9 : 46e9))
        return ["The part for / needs at least 46 GB, or 30 GB and a part for swap"];
    if (!at("/boot"))
        return ["Choose a part for /boot: ext4, 1 GB"];
    if (at("/boot").size < 1e9)
        return ["The part for /boot needs at least 1 GB"];
    if (!at("/efi"))
        return ["Choose a part for EFI: the PC starts from it"];
    return null;
}

// This one stays: the clicks of the page as muda-install takes them (os/installer/PLAN.md, Advanced)
function request(disks, clicks) {
    const steps = [], mounts = {};
    const named = c => {
        const there = disks.find(d => d.serial === c.disk)?.partitions.find(p => p.id === c.part);
        return there ? { id: there.id, start: there.start, size: there.size } : c.part;
    };
    const same = (a, b) => (a?.id ?? a) === (b?.id ?? b);
    const drop = gone => {
        for (let i = steps.length - 1; i >= 0; i--)
            if (gone(steps[i]))
                steps.splice(i, 1);
    };
    const free = part => {
        for (const at in mounts)
            if (same(mounts[at].part, part))
                delete mounts[at];
    };
    for (const c of flat(disks, clicks)) {
        const part = named(c);
        const format = steps.find(s => s.do === "format" && same(s.part, part));
        if (c.do === "table") {
            drop(s => s.disk === c.disk);
            for (const at in mounts)
                if (mounts[at].disk === c.disk)
                    delete mounts[at];
            steps.push({ do: "table", disk: c.disk });
        } else if (c.do === "new") {
            steps.push({ do: "make", disk: c.disk, start: c.start, size: c.size, as: c.id });
            steps.push({ do: "format", disk: c.disk, part: c.id, fs: c.fs, label: c.name ?? "", lock: false });
        } else if (c.do === "delete") {
            drop(s => same(s.part, part) || s.as === part);
            free(part);
            if (part.id)
                steps.push({ do: "delete", disk: c.disk, part });
        } else if (c.do === "format") {
            drop(s => (s.do === "format" || s.do === "name") && same(s.part, part));
            free(part);
            steps.push({ do: "format", disk: c.disk, part, fs: c.fs, label: "", lock: false });
        } else if (c.do === "resize") {
            drop(s => s.do === "resize" && same(s.part, part));
            steps.push({ do: "resize", disk: c.disk, part, size: c.size });
        } else if (c.do === "name") {
            if (format)
                format.label = c.name;
            else {
                drop(s => s.do === "name" && same(s.part, part));
                steps.push({ do: "name", disk: c.disk, part, name: c.name });
            }
        } else if (c.do === "lock") {
            format.lock = !format.lock;
        } else if (c.do === "use") {
            free(part);
            if (c.use)
                mounts[c.use] = { disk: c.disk, part, at: c.use };
        }
    }
    return { steps, mounts: Object.values(mounts) };
}
