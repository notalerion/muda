// SPDX-License-Identifier: GPL-3.0-or-later
// What a right click on the taskbar offers, the same in every style.
// Entries: { text, action, checked }, { type: "separator" }. part: "bar", "clock", "bell", "sound",
// "network", "battery", "language", "corner" or "program:KEY"; anything else is "bar". actions: { taskView, clock }, what
// only the style itself can open; one that is missing leaves its entry out.
.pragma library

const MOST_BESIDE = 5;
const LONGEST_TITLE = 40;

function shortened(title) {
    return title.length > LONGEST_TITLE ? `${title.slice(0, LONGEST_TITLE - 1)}…` : title;
}

function items(part, services, screenName, actions) {
    const tr = text => services.i18n.tr(text);
    const page = (text, name) => ({ text: tr(text), action: () => services.session.openSettings(name) });
    const line = { type: "separator" };
    const desktop = { text: tr("Show the desktop"), action: () => services.wm.showDesktop() };
    const quiet = { text: tr("Do not disturb"), checked: Boolean(services.notifications.dnd), action: () => services.notifications.toggleDnd() };

    if (part.startsWith("program:")) {
        const button = services.taskbar.programsOn(screenName).find(p => p.key === part.slice("program:".length));
        const sound = button ? services.taskbar.soundOf(button) : "";
        const place = button ? services.programPlaces.lineFor(button) : null;
        const own = [
            ...(sound !== "" ? [{ text: (sound === "on" ? tr("Mute %1") : tr("Sound on for %1")).arg(button.name), action: () => services.taskbar.toggleSound(button) }] : []),
            ...(place ? [place] : [])
        ];
        return [...own, ...(own.length > 0 ? [line] : []), ...items("bar", services, screenName, actions)];
    }
    switch (part) {
    case "clock":
        return [page("Adjust date and time", "time"), page("Notification settings", "notifications"), line, quiet];
    case "bell":
        return [quiet, page("Notification settings", "notifications")];
    case "sound":
        return [page("Open volume mixer", "volume-mixer"), page("Sound settings", "sound")];
    case "network":
        return [{ text: tr("Diagnose network problems"), action: () => services.network.diagnose() }, page("Network and Internet settings", "network")];
    case "battery":
        return [page("Power and sleep settings", "power")];
    case "language":
        return [page("Keyboard settings", "language")];
    case "corner":
        return [desktop, line, page("Taskbar settings", "taskbar")];
    }
    const arrange = (text, how) => ({ text: tr(text), action: () => services.wm.arrange(how, screenName) });
    const out = [
        { text: tr("Task Manager"), action: () => services.session.execApp("taskManager") },
        page("Taskbar settings", "taskbar"),
        line,
        desktop
    ];
    if (actions?.taskView)
        out.push({ text: tr("Task View"), action: actions.taskView });
    out.push(line, arrange("Cascade windows", "cascade"), arrange("Show windows stacked", "stacked"), arrange("Show windows side by side", "side_by_side"));
    if (services.wm.arranged)
        out.push(arrange("Undo arranging the windows", "undo"));
    const beside = services.elsewhere.windowsBeside(screenName).slice(0, MOST_BESIDE);
    if (beside.length > 0)
        out.push(line, ...beside.map(w => ({ text: tr("Bring %1 here").arg(shortened(w.title)), action: () => services.elsewhere.bring(w.address, screenName) })));
    if (actions?.canLock)
        out.push(line, {
            text: tr("Lock the taskbar"),
            checked: Boolean(services.taskbar.get("locked")),
            action: () => services.taskbar.set("locked", !services.taskbar.get("locked"))
        });
    return out;
}
