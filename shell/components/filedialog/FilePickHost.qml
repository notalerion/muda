// SPDX-License-Identifier: GPL-3.0-or-later
// From: the dialog in modules/signin/SignInHost.qml
import QtQuick
import Quickshell
import qs.services

Scope {
    id: root

    function show(): void {
        if (FilePick.asked)
            dialog.open();
    }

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
            dialog.activeAsync = false;
            Qt.callLater(root.show);
        }
    }
}
