// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    readonly property alias currentText: fieldInput.text

    readonly property color fgColor: root.kit?.fg ?? "#f2f2f2"
    readonly property color subfgColor: root.kit?.subfg ?? "#8c8c8c"
    readonly property color mutedColor: root.kit?.mutedFg ?? "#5c5c5c"
    readonly property color inputBg: root.kit?.inputBg ?? "#0a0a0a"
    readonly property color inputBorder: root.kit?.inputBorder ?? "#2a2a2a"
    readonly property color inputFocus: root.kit?.inputFocusBorder ?? "#f2f2f2"
    readonly property color accentColor: root.kit?.accent ?? "#d71921"
    readonly property color errorColor: root.kit?.danger ?? "#d71921"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Space Grotesk"
    readonly property string monoFont: root.kit?.monoFont ?? "Space Mono"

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
    implicitHeight: Math.max(58, contentRow.implicitHeight + 24)

    RowLayout {
        id: contentRow

        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 14

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: root.labelText
                textFormat: Text.PlainText
                color: root.fgColor
                font.family: root.fontFamily
                font.pixelSize: 14
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: (root.isError && root.errText !== "") || root.subText !== ""
                text: (root.isError && root.errText !== "") ? root.errText : root.subText
                textFormat: Text.PlainText
                color: (root.isError && root.errText !== "") ? root.errorColor : root.subfgColor
                font.family: root.fontFamily
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }

        // Rounded Nothing text input
        Rectangle {
            Layout.preferredWidth: root.smallField ? 120 : 220
            Layout.maximumWidth: Math.round(root.width * 0.48)
            implicitHeight: 34
            radius: 12
            color: root.inputBg
            border.width: 1
            border.color: root.isError ? root.errorColor : (fieldInput.activeFocus ? root.inputFocus : root.inputBorder)
            Layout.alignment: Qt.AlignVCenter

            Text {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                verticalAlignment: Text.AlignVCenter
                text: String(root.control?.placeholderText ?? "")
                textFormat: Text.PlainText
                visible: fieldInput.text === "" && text !== ""
                color: root.mutedColor
                font.family: root.fontFamily
                font.pixelSize: 13
                elide: Text.ElideRight
            }

            TextInput {
                id: fieldInput

                activeFocusOnTab: true
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                color: root.fgColor
                selectionColor: root.accentColor
                font.family: root.monoFont
                font.pixelSize: 13
                clip: true
                text: String(root.control?.value ?? "")
                maximumLength: Number(root.control?.maximumLength ?? 32767)
                validator: root.control?.validator ?? null

                onTextEdited: {
                    if (root.control && typeof root.control.valueEdited === "function")
                        root.control.valueEdited(text);
                }
                onEditingFinished: {
                    if (root.control && typeof root.control.editingFinished === "function")
                        root.control.editingFinished(text);
                }
            }
        }
    }
}
