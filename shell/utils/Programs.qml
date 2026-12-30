// SPDX-License-Identifier: GPL-3.0-or-later
// The installed programs, told once and only when something about them is new.
// Quickshell looks through all .desktop files again whenever any file comes or goes in the home folder (it watches every folder
// above them), tells each program one by one, and makes those that lie in two folders anew each time. Whoever listened to it
// directly did all its work again: 2 s of a standing shell, every time some program wrote its settings.
pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    // DesktopEntry each. New also when only the objects are, because the old ones are gone then
    property var list: []
    // One more when a program came, went or says something else about itself
    property int revision: 0
    property string said: ""

    function take(): void {
        const now = [...DesktopEntries.applications.values];
        const said = Qt.md5(now.map(e => [e.id, e.name, e.icon, e.genericName, e.comment, e.execString, e.startupClass, e.runInTerminal,
            e.categories, e.keywords, e.actions.map(a => `${a.id} ${a.name} ${a.icon}`)].join("\u0001")).sort().join("\n"));
        const known = new Set(root.list);
        if (said !== root.said || now.some(e => !known.has(e)))
            root.list = now;
        if (said !== root.said) {
            root.said = said;
            root.revision += 1;
        }
    }

    Component.onCompleted: root.take()

    Connections {
        target: DesktopEntries

        function onApplicationsChanged(): void {
            root.take();
        }
    }
}
