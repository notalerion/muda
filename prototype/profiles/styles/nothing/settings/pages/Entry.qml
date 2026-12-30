// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import ".."

FieldPill {
    id: root

    property bool secret: false

    signal accepted

    width: root.ownWidth
    input.echoMode: root.secret ? TextInput.Password : TextInput.Normal
    input.inputMethodHints: root.secret ? Qt.ImhSensitiveData | Qt.ImhNoPredictiveText : Qt.ImhNone
    input.onAccepted: root.accepted()
}
