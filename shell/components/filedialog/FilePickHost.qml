// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import qs.services

Scope {
    FileDialog {
        id: dialog

        title: FilePick.asked?.title ?? ""
        nameFilters: FilePick.asked?.patterns ?? []
        filters: FilePick.asked?.kinds ?? 0
        onAccepted: path => FilePick.answer(path)
        onRejected: FilePick.asked = null
    }

    Connections {
        target: FilePick

        function onAskedChanged(): void {
            // Who asks while a window is open gets a fresh one, with nothing chosen for somebody else
            dialog.open = false;
            dialog.open = FilePick.asked !== null;
        }
    }
}
