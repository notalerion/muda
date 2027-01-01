pragma Singleton

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.utils
import "senders.js" as Senders

Singleton {
    id: root

    readonly property var senders: kept.values.senders
    readonly property var byNotice: kept.values.notices
    readonly property var list: Senders.latestFirst(root.senders)

    function find(id: string): var {
        return root.senders[id] ? Object.assign({ id }, Senders.standard, root.senders[id]) : null;
    }

    function ofNotice(noticeId: string): var {
        return root.find(root.byNotice[noticeId] ?? "");
    }

    // The first notice may come before the file is read
    function choiceFor(sender: var): var {
        if (!kept.settled)
            kept.waitForJob();
        return (sender ? root.find(sender.id) : null) ?? Senders.standard;
    }

    function heard(sender: var, noticeId: string, present: var): void {
        const there = new Set(present);
        const notices = Object.keys(root.byNotice).filter(id => there.has(id)).reduce((all, id) => Object.assign(all, { [id]: root.byNotice[id] }), {});
        kept.change({ senders: Senders.heard(root.senders, sender, Date.now()), notices: Object.assign(notices, { [noticeId]: sender.id }) });
    }

    // part: { on, sound, lock, through }
    function choose(id: string, part: var): void {
        if (root.senders[id])
            kept.change({ senders: Object.assign({}, root.senders, { [id]: Object.assign({}, root.senders[id], part) }) });
    }

    // For the notice itself: { words, buttons: [{ text, part }] }
    function offer(sender: var): var {
        if (!sender)
            return { words: "", buttons: [] };
        if (!sender.on)
            return { words: Tr.tr("%1 is turned off").arg(sender.name), buttons: [{ text: Tr.tr("Undo"), part: { on: true } }] };
        return {
            words: sender.sound ? "" : Tr.tr("%1 comes without sound").arg(sender.name),
            buttons: [
                { text: Tr.tr("Turn off for %1").arg(sender.name), part: { on: false } },
                sender.sound ? { text: Tr.tr("Without sound"), part: { sound: false } } : { text: Tr.tr("Undo"), part: { sound: true } }
            ]
        };
    }

    function summary(sender: var): string {
        return !sender.on ? Tr.tr("Off") : sender.sound ? Tr.tr("On") : Tr.tr("Without sound");
    }

    Kept {
        id: kept

        name: "notice-senders"
        standards: ({ senders: {}, notices: {} })
    }
}
