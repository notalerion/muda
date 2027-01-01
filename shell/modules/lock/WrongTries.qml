// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at pam_faillock (its count is gone after the right password) and Notifs.tellMissed
// Tells after the unlocking that wrong passwords were typed meanwhile. It only listens, and Pam.qml loads it apart
import QtQuick
import Quickshell
import Quickshell.Services.Pam
import Caelestia.I18n
import qs.profiles.services
import qs.utils

Scope {
    id: root

    required property Pam pam

    readonly property int manyTries: 3
    readonly property int ownSlip: 120000
    readonly property string about: "wrong-tries"
    property bool somethingTyped: false

    function count(): void {
        const now = Date.now();
        const { tries, first } = kept.values;
        kept.put({ tries: tries + 1, first: tries > 0 ? first : now, last: now });
    }

    function tellAndForget(): void {
        const { tries, first, last } = kept.values;
        if (tries === 0)
            return;
        if (tries >= root.manyTries || Date.now() - first > root.ownSlip)
            notices.tell(Tr.trN("%n wrong password while the screen was locked", "%n wrong passwords while the screen was locked", tries), root.when(new Date(last)), "dialog-password", { about: root.about, options: ["-w"] });
        kept.put({});
    }

    function when(last: date): string {
        const time = Tr.formatDateTime(last, Units.twelveHourClock ? "h:mm A" : "HH:mm");
        return last.toDateString() === new Date().toDateString() ? Tr.tr("The last one was at %1.").arg(time) : Tr.tr("The last one was on %1 at %2.").arg(Tr.formatDateTime(last, "d MMM")).arg(time);
    }

    Connections {
        target: root.pam.passwd

        function onActiveChanged(): void {
            if (root.pam.passwd.active)
                root.somethingTyped = root.pam.buffer !== "";
        }

        function onCompleted(result: int): void {
            if (root.somethingTyped && (result === PamResult.Failed || result === PamResult.MaxTries))
                root.count();
        }
    }

    Connections {
        target: root.pam.lock

        function onSecureChanged(): void {
            if (root.pam.lock.secure)
                notices.takeBack(root.about);
            else
                root.tellAndForget();
        }
    }

    Kept {
        id: kept

        name: "wrong-tries"
        folder: `${Quickshell.env("XDG_RUNTIME_DIR") || Paths.state}/muda-lock`
        standards: ({ tries: 0, first: 0, last: 0 })
    }

    Notices {
        id: notices

        app: Tr.tr("Security")
    }
}
