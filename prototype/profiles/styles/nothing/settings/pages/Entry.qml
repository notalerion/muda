// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import ".."

FieldPill {
    id: root

    property bool secret: false
    property string keysNote: ""

    signal accepted

    width: root.ownWidth
    note: root.secret && root.input.activeFocus ? root.keysNote : ""
    input.echoMode: root.secret ? TextInput.Password : TextInput.Normal
    input.inputMethodHints: root.secret ? Qt.ImhSensitiveData | Qt.ImhNoPredictiveText : Qt.ImhNone
    input.onAccepted: root.accepted()
}
