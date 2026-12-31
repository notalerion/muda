// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, moved as it was
import QtQuick
import "steps.js" as Steps

Column {
    required property var app

    spacing: 12

    Choice {
        fixed: true
        visible: !!app.job
        title: T.tr("What will happen")
        chosen: app.says.some(s => s.loses)
        mark: "!"

        Todo {
            y: 8
            says: [...app.says.filter(s => s.first), ...app.says.filter(s => s.loses && !s.first), ...app.says.filter(s => !s.loses)]
        }
    }
    Choice {
        fixed: true
        visible: !app.custom
        title: T.tr("Will be erased")
        text: [app.beside ? null : app.home, app.second ? app.other : null].filter(d => d).map(d => `${T.tr("%1, serial number %2", `${d.name}, ${app.human(d.size)}`, d.serial)}${d.windows ? T.tr(", with Windows") : ""}. ${app.content(d)}`).join("\n") || T.tr("Nothing")
        chosen: !app.beside || app.second
        mark: "!"
    }
    Choice {
        fixed: true
        readonly property var kept: app.job ? app.now.filter(d => d.partitions.some(p => !p.fresh) || !app.job.steps.some(t => t.disk === d.serial)) : app.now.filter(d => d === app.home ? app.beside : d !== app.other || !app.second)

        visible: kept.length > 0
        title: T.tr("Stays as it is")
        // Of a disk with steps, each part whose files are still there
        text: kept.map(d => app.job?.steps.some(t => t.disk === d.serial) ? T.tr("%1 on %2", d.partitions.filter(p => !p.fresh).map(p => `${p.label || T.tr(p.what)} (${app.human(p.size)})`).join(", "), app.named(d)) : `${app.called(d)}. ${app.content(d)}`).join("\n")
    }
    Choice {
        fixed: true
        visible: !app.custom
        title: T.tr("Muda")
        text: T.tr("%1 on %2", app.human((app.beside ? app.taken : app.all) * 1e9), app.named(app.home)) + (app.moved.length ? ".  " + T.tr("On %1: %2", app.named(app.other), app.moved.map(n => T.tr(n)).join(", ")) : "")

        DiskBar {
            parts: app.diskOne
        }
    }
    Choice {
        fixed: true
        visible: !app.custom
        title: T.tr("Lock")
        text: T.tr(({ all: app.second ? "Both disks, with a password at the start" : "The system, with a password at the start", second: "Only Disk 2", none: "None. The files can be read by anybody with the disk" })[app.lock])
    }
    Choice {
        fixed: true
        title: T.tr("Programs that come too")
        text: app.offers.filter(o => app.choices.includes(o.id)).map(o => `${T.tr(o.name)}: ${T.tr(o.text)}`).join("\n") || T.tr("Nothing")
    }
    Choice {
        visible: app.risky
        many: true
        title: T.tr("I have a copy of my files")
        text: T.tr(Steps.danger(app.now.reduce((all, d) => all.concat(d.partitions), []).find(p => p.windows && app.job?.steps.some(s => s.do === "resize" && Steps.same(s.part, p.part))))) + "."
        chosen: app.copied
        onPicked: app.copied = !app.copied
    }
}
