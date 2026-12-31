.pragma library

// The page Advanced: each click becomes a step for "muda-install steps" (os/installer/PLAN.md), which says what the disks
// would look like. Nothing is calculated here.

const MIB = 1048576;
// What can be made, and how everything is called
const kinds = { btrfs: "btrfs", ext4: "ext4", exfat: "exFAT", ntfs: "NTFS", fat32: "FAT32", swap: "Swap" };
const names = Object.assign({ vfat: "FAT32", BitLocker: "BitLocker" }, kinds);
const uses = { "": "Not used", "/": "/", "/boot": "/boot", "/efi": "EFI", "/home": "/home", "/data/projects": "Projects", "/data/machines": "Virtual machines", "/data/backups": "Backups", swap: "Swap" };
const fits = { "/": ["btrfs"], "/boot": ["ext4"], "/efi": ["fat32"], swap: ["swap"] };

function whole(size) {
    return Math.floor(size / MIB) * MIB;
}

// A part is { id, start, size } as "disks" gave it, or "new1"
function same(a, b) {
    return JSON.stringify(a) === JSON.stringify(b);
}

// What to ask after a click: { do, disk, part, or start of a free space, size, fs, name, use }, "usual" is "Put Muda here"
function ask(job, c) {
    const steps = [...job.steps], format = steps.find(s => s.do === "format" && same(s.part, c.part));
    let mounts = [...job.mounts];
    const number = 1 + Math.max(0, ...steps.filter(s => s.as).map(s => Number(s.as.slice(3))));
    if (c.do === "usual")
        return { steps, mounts, muda: { disk: c.disk, start: c.start, lock: true, number } };
    if (c.do === "new")
        steps.push({ do: "make", disk: c.disk, start: c.start, size: c.size, as: `new${number}` }, { do: "format", disk: c.disk, part: `new${number}`, fs: c.fs, label: "", lock: false });
    else if (c.do === "table")
        steps.push({ do: "table", disk: c.disk });
    else if (c.do === "delete")
        steps.push({ do: "delete", disk: c.disk, part: c.part });
    else if (c.do === "resize")
        steps.push({ do: "resize", disk: c.disk, part: c.part, size: c.size });
    else if (c.do === "format")
        steps.push({ do: "format", disk: c.disk, part: c.part, fs: c.fs, label: "", lock: false });
    else if (c.do === "name")
        steps.push(format ? Object.assign({}, format, { label: c.name }) : { do: "name", disk: c.disk, part: c.part, name: c.name });
    else if (c.do === "lock")
        steps.push(Object.assign({}, format, { lock: !format.lock }));
    if (c.do === "table")
        mounts = mounts.filter(m => m.disk !== c.disk);
    if (["delete", "format", "use"].includes(c.do))
        mounts = mounts.filter(m => !same(m.part, c.part) && m.at !== c.use);
    if (c.do === "use" && c.use)
        mounts.push({ disk: c.disk, part: c.part, at: c.use });
    return { steps, mounts };
}

// One sentence for each part, not for each step: [{ text: [sentence, values…], loses, first }]
function says(disks, job, human, content, named) {
    const out = (job.warnings ?? []).map(w => ({ loses: true, first: true, text: [w] }));
    const say = (loses, ...text) => out.push({ loses, text });
    const disk = serial => disks.find(d => d.serial === serial);
    const find = step => disk(step.disk).partitions.find(p => same(p.part, step.part));
    const who = step => ({ name: find(step).label || find(step).what, size: human(find(step).size) });
    const kind = f => kinds[f.fs] + (f.label ? ` “${f.label}”` : "");
    const used = m => say(false, "%1 on %2 is used for %3", who(m), named(disk(m.disk)), uses[m.at]);
    for (const step of job.steps) {
        const name = named(disk(step.disk));
        const at = job.mounts.find(m => same(m.part, step.part ?? step.as));
        if (step.do === "table")
            say(step.loses, step.loses ? "%1 is emptied, with everything on it. %2" : "%1 gets a new, empty table", name, content(disk(step.disk)));
        else if (step.do === "delete")
            say(true, "%1 on %2 is deleted, with everything in it", who(step), name);
        else if (step.do === "resize") {
            say(false, "%1 on %2 becomes %3. What is in it stays", who(step), name, human(step.size));
            out.push({ loses: true, first: true, text: [danger(find(step))] });
        } else if (step.do === "name")
            say(false, "%1 on %2 is called “%3”", who(step), name, step.name);
        else if (step.do === "make") {
            const f = job.steps.find(s => s.do === "format" && s.part === step.as);
            say(false, "A new part of %1 is made on %2 with %3" + (at ? ", for %4" : "") + (f.lock ? ", locked" : ""), human(step.size), name, kind(f), at ? uses[at.at] : "");
        } else if (step.part.id) {
            say(true, "%1 on %2 is formatted with %3, everything in it is lost", who(step), name, kind(step));
            if (at)
                used(at);
            if (step.lock)
                say(false, "%1 on %2 is locked with the password", who(step), name);
        }
    }
    for (const m of job.mounts)
        if (m.part.id && !job.steps.some(s => s.do === "format" && same(s.part, m.part)))
            used(m);
    return out;
}

// Seen in the check "power" of os/test/disk-check.sh
function danger(part) {
    return part?.windows ? "Make a copy of your files first. If the power goes off during this step, Windows can be damaged" : "Make a copy of your files first. If the power goes off during this step, they can be damaged";
}
