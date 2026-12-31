// SPDX-License-Identifier: GPL-3.0-or-later
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.I18n
import qs.profiles.services
import qs.utils

// The picture of the user, for every style: the one of AccountsService (also the sign-in screen
// shows it), then ~/.face.icon, then ~/.face. "" without one.
Singleton {
    id: root

    // Carries the time of the file, so that a new picture under the same name is drawn at once
    property string source: ""

    readonly property var places: [Quickshell.env("MUDA_USER_AVATAR"), `/var/lib/AccountsService/icons/${Quickshell.env("USER")}`, `${Paths.home}/.face.icon`, `${Paths.home}/.face`].filter(Boolean).map(String)

    function refresh(): void {
        shell.call(["-c", 'for f; do [ -r "$f" ] && [ -s "$f" ] && stat -Lc "%Y%s %n" -- "$f" && exit; done', "sh", ...root.places], said => {
            const [, stamp, file] = said.text.trim().match(/^(\d+) (.+)$/) ?? [];
            root.source = file ? `file://${file.split("/").map(encodeURIComponent).join("/")}?${stamp}` : "";
        });
    }

    // Chosen in the dashboard, which keeps it in ~/.face. AccountsService takes no videos and
    // nothing above 1 MB: then its old picture goes, or it would hide the new one
    function choose(path: string): void {
        const helper = Quickshell.shellPath("profiles/services/accounts.py");
        shell.call(["-c", 'case $(file -bL --mime-type -- "$2") in image/*) python3 "$1" picture "$2" | grep -q "\\"ok\\": true" && exit ;; esac; python3 "$1" picture ""', "sh", helper, path], root.refresh);
    }

    function pick(): void {
        FilePick.picture(Tr.tr("Select a profile picture"), true, path => {
            if (CUtils.copyFile(Qt.resolvedUrl(path), Qt.resolvedUrl(`${Paths.home}/.face`))) {
                root.choose(path);
                // TRANSLATORS: %1 = a file path
                notices.tell(Tr.tr("Profile picture changed"), Tr.tr("Profile picture changed to %1").arg(Paths.shortenHome(path)), "user-identity", { options: ["-u", "low", "-h", `STRING:image-path:${path}`] });
            } else {
                // TRANSLATORS: %1 = a file path
                notices.tell(Tr.tr("Unable to change profile picture"), Tr.tr("Failed to change profile picture to %1").arg(Paths.shortenHome(path)), "dialog-error", { options: ["-u", "critical"] });
            }
        });
    }

    Component.onCompleted: root.refresh()

    Notices {
        id: notices

        app: "Muda"
    }

    HelperProcess {
        id: shell

        script: "sh"
        text: true
    }

    // Only watched, never read into memory
    Instantiator {
        model: root.places

        FileView {
            required property string modelData

            path: modelData
            preload: false
            printErrors: false
            watchChanges: true
            onFileChanged: root.refresh()
        }
    }
}
