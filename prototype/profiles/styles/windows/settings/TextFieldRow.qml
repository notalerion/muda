// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import qs.pieces
import QtQuick.Layouts
import ".." as Style

FluentRow {
    id: root

    readonly property alias currentText: fieldInput.text
    readonly property alias input: fieldInput

    readonly property string errText: String(root.control?.errorText ?? "")
    readonly property string keysNote: fieldInput.activeFocus ? String(root.control?.keysNote ?? "") : ""
    readonly property string noteText: [root.keysNote, root.isError && root.errText !== "" ? root.errText : String(root.control?.subtext ?? "")].filter(Boolean).join(" · ")
    readonly property bool smallField: Boolean(root.control?.smallField ?? false)
    readonly property bool isError: {
        const fn = root.control?.validate;
        if (typeof fn === "function")
            return !fn(fieldInput.text);
        return false;
    }

    function clear(): void {
        Secret.wipe(fieldInput);
    }

    note: root.noteText
    subColor: root.isError && root.errText !== "" ? root.kit.closeHover : root.subfgColor
    off: !root.enabled
    place: [
        // Fluent 2 TextBox
        Rectangle {
            Layout.preferredWidth: root.smallField ? 120 : 220
            Layout.maximumWidth: Math.round(root.width * 0.48)
            implicitHeight: 32
            radius: 4
            color: root.kit.inputBg
            border.width: 1
            border.color: root.isError ? root.kit.closeHover : (fieldInput.activeFocus ? root.kit.accent : root.kit.inputBorder)
            Layout.alignment: Qt.AlignVCenter

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 1
                anchors.rightMargin: 1
                height: (fieldInput.activeFocus || root.isError) ? 2 : 1
                radius: 1
                color: root.isError ? root.kit.closeHover : (fieldInput.activeFocus ? root.kit.accent : root.kit.inputBottomBorder)
            }

            Text {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: Text.AlignVCenter
                text: String(root.control?.placeholderText ?? "")
                visible: fieldInput.text === "" && text !== ""
                color: root.kit.mutedFg
                font.family: root.fontFamily
                font.pixelSize: Style.Looks.text(14)
                elide: Text.ElideRight
            }

            TextInput {
                id: fieldInput

                Accessible.name: root.heading

                activeFocusOnTab: true
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                color: root.fgColor
                selectionColor: root.kit.accent
                font.family: root.fontFamily
                font.pixelSize: Style.Looks.text(14)
                clip: true
                text: String(root.control?.value ?? "")
                maximumLength: Number(root.control?.maximumLength ?? 32767)
                validator: root.control?.validator ?? null
                echoMode: root.control?.secret ? TextInput.Password : TextInput.Normal
                inputMethodHints: root.control?.secret ? Qt.ImhSensitiveData | Qt.ImhNoPredictiveText : Qt.ImhNone

                onTextEdited: {
                    if (root.control && typeof root.control.valueEdited === "function")
                        root.control.valueEdited(text);
                }
                onAccepted: {
                    if (root.control && typeof root.control.accepted === "function")
                        root.control.accepted(text);
                }
                onEditingFinished: {
                    if (root.control && typeof root.control.editingFinished === "function")
                        root.control.editingFinished(text);
                }

                HoverHandler {
                    cursorShape: Qt.IBeamCursor
                }
            }
        }
    ]
}
