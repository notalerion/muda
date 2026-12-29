// SPDX-License-Identifier: GPL-3.0-or-later
// What a right click on the taskbar offers, the same in every style.
// Entries: { text, action, checked }, { type: "separator" }. part: "bar", "clock", "bell", "sound",
// "network", "battery", "language" or "corner"; anything else is "bar". actions: { taskView, clock }, what
// only the style itself can open; one that is missing leaves its entry out.
.pragma library

function items(part, services, screenName, actions) {
    const tr = text => services.i18n.tr(text);
    const page = (text, name) => ({ text: tr(text), action: () => services.session.openSettings(name) });
    const line = { type: "separator" };
    const desktop = { text: tr("Show the desktop"), action: () => services.wm.showDesktop() };
    const quiet = { text: tr("Do not disturb"), checked: Boolean(services.notifications.dnd), action: () => services.notifications.toggleDnd() };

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
    if (actions?.canLock)
        out.push(line, {
            text: tr("Lock the taskbar"),
            checked: Boolean(services.taskbar.get("locked")),
            action: () => services.taskbar.set("locked", !services.taskbar.get("locked"))
        });
    return out;
}
