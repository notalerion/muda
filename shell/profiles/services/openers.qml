// SPDX-License-Identifier: GPL-3.0-or-later
// "You have new apps that can open this type of file": looks when the list of programs changes, and keeps what opens the common kinds (openers.rs).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Models
import qs.modules.nexus
import qs.utils
import Caelestia.I18n

Scope {
    id: root

    HelperProcess {
        id: helper

        script: `file://${Paths.core}`
    }

    Connections {
        target: ProgramFiles

        function onRevisionChanged(): void {
            settled.restart();
        }
    }

    // An installation changes the list several times
    Timer {
        id: settled

        interval: 5000
        running: true
        onTriggered: helper.call(["openers", Quickshell.shellPath("assets/programs.json")], said => {
            if (!said.ok || said.new.length === 0)
                return;
            notices.takeBack("openers");
            notices.tell(Tr.tr("You have new apps that can open this type of file"), said.new.slice(0, 3).map(n => n.name).join(", "), "preferences-desktop-default-applications", {
                about: "openers",
                buttons: [["default", Tr.tr("Choose")]],
                pressed: () => WindowFactory.openPage("default-apps")
            });
        }, null)
    }

    Notices {
        id: notices

        app: Tr.tr("Default apps")
    }
}
