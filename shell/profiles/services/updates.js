// SPDX-License-Identifier: GPL-3.0-or-later
// From: updates.qml. Values only: how far a run is, and until when nobody looks
.pragma library

// About how much of the time each part takes
const WEIGHTS = { muda: 60, point: 4, lists: 3, download: 40, install: 30, finish: 6, mend: 8, parts: 1, back: 1, aur: 12, flatpak: 6, fit: 20, check: 3 };
const INSTALL = ["point", "lists", "download", "install", "finish"];
const OF_SYSTEM = { install: INSTALL, rest: INSTALL, undo: ["install", "finish"], muda: ["parts"], point: ["point"], back: ["back"] };

function partsOf(step, run, points) {
    if (step.name !== "system")
        return [step.name];
    const parts = (OF_SYSTEM[run.kind] ?? []).filter(p => p !== "point" || run.kind === "point" || points);
    return run.mended ? ["mend", ...parts] : parts;
}

function stateOf(step, current, index, at) {
    if (step.state === "done")
        return "done";
    const here = step.state === "failed" ? "failed" : current ? "now" : "waiting";
    const place = here === "failed" ? Math.max(0, at) : at;
    return here === "waiting" || index > place ? "waiting" : index < place ? "done" : here;
}

// The parts of a run in their order: [{ key, weight, state: done, now, failed or waiting }]. points: one is made before an update
function stages(run, points) {
    const phase = run.phase === "keys" ? "lists" : run.phase;
    const list = [];
    for (const step of run.steps ?? []) {
        const parts = partsOf(step, run, points);
        const at = step.name === "system" ? parts.indexOf(phase) : 0;
        const current = run.state === "working" && step.name === run.step;
        parts.forEach((key, i) => list.push({ key, weight: WEIGHTS[key] ?? 3, state: stateOf(step, current, i, at) }));
    }
    return list;
}

function share(stages, part) {
    const sum = of => stages.reduce((all, s) => all + s.weight * of(s), 0);
    return stages.length > 0 ? sum(s => s.state === "done" ? 1 : s.state === "now" ? Math.max(0, part) : 0) / sum(() => 1) : 0;
}

function quietUntil(settings, now) {
    const pause = Math.max(0, (settings.pausedUntil ?? 0) * 1000);
    const { quietFrom: from, quietTo: to } = settings;
    if (!settings.quiet || from === to)
        return pause;
    const hour = now.getHours();
    if (from < to ? hour < from || hour >= to : hour < from && hour >= to)
        return pause;
    const end = new Date(now);
    end.setHours(to, 0, 0, 0);
    if (end <= now)
        end.setDate(end.getDate() + 1);
    return Math.max(pause, end.getTime());
}
