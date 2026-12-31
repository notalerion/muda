// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    readonly property alias currentText: fieldInput.text
    readonly property alias input: fieldInput

    readonly property color fgColor: root.kit.fg
    readonly property color subfgColor: root.kit.subfg
    readonly property color mutedColor: root.kit.mutedFg
    readonly property color inputBg: root.kit.inputBg
    readonly property color inputBorder: root.kit.inputBorder
    readonly property color inputBottom: root.kit.inputBottomBorder
    readonly property color accentColor: root.kit.accent
    readonly property color errorColor: root.kit.closeHover
    readonly property string fontFamily: root.kit.fontFamily

    readonly property string labelText: String(root.control?.label ?? "")
    readonly property string subText: String(root.control?.subtext ?? "")
    readonly property string errText: String(root.control?.errorText ?? "")
    readonly property bool smallField: Boolean(root.control?.smallField ?? false)
    readonly property bool isError: {
        const fn = root.control?.validate;
        if (typeof fn === "function")
            return !fn(fieldInput.text);
        return false;
    }

    function clear(): void {
        fieldInput.text = "";
    }

    implicitWidth: 360
    implicitHeight: Math.max(68, contentRow.implicitHeight + 24)

    RowLayout {
        id: contentRow

        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 20

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: root.labelText
                color: root.fgColor
                font.family: root.fontFamily
                font.pixelSize: 14
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: (root.isError && root.errText !== "") || root.subText !== ""
                text: (root.isError && root.errText !== "") ? root.errText : root.subText
                color: (root.isError && root.errText !== "") ? root.errorColor : root.subfgColor
                font.family: root.fontFamily
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }

        // Fluent 2 TextBox
        Rectangle {
            Layout.preferredWidth: root.smallField ? 120 : 220
            Layout.maximumWidth: Math.round(root.width * 0.48)
            implicitHeight: 32
            radius: 4
            color: root.inputBg
            border.width: 1
            border.color: root.isError ? root.errorColor : (fieldInput.activeFocus ? root.accentColor : root.inputBorder)
            Layout.alignment: Qt.AlignVCenter

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 1
                anchors.rightMargin: 1
                height: (fieldInput.activeFocus || root.isError) ? 2 : 1
                radius: 1
                color: root.isError ? root.errorColor : (fieldInput.activeFocus ? root.accentColor : root.inputBottom)
            }

            Text {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: Text.AlignVCenter
                text: String(root.control?.placeholderText ?? "")
                visible: fieldInput.text === "" && text !== ""
                color: root.mutedColor
                font.family: root.fontFamily
                font.pixelSize: 14
                elide: Text.ElideRight
            }

            TextInput {
                id: fieldInput

                activeFocusOnTab: true
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                color: root.fgColor
                selectionColor: root.accentColor
                font.family: root.fontFamily
                font.pixelSize: 14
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
    }
}
