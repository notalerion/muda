// SPDX-License-Identifier: GPL-3.0-or-later
// From: the dialog in modules/signin/SignInHost.qml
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
            if (FilePick.asked)
                dialog.open();
        }
    }
}
