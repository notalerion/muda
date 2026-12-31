pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus.common

KitRow {
    id: root

    property alias label: words.text
    property string subtext
    property string value
    property alias placeholderText: input.placeholderText
    property string errorText
    property alias maximumLength: input.maximumLength
    property alias validate: input.validate
    property alias validator: input.validator
    property bool smallField
    property bool secret
    readonly property alias field: input

    readonly property string text: root.useKit ? String(root.kitItem?.currentText ?? "") : input.text

    signal valueEdited(value: string)
    signal editingFinished(value: string)
    signal accepted(value: string)

    function clear(): void {
        input.clear();
        if (root.kitItem && typeof root.kitItem.clear === "function")
            root.kitItem.clear();
    }

    function write(words: string): void {
        (root.kitItem?.input ?? input).text = words;
    }

    function takeKeys(): void {
        (root.kitItem?.input ?? input).forceActiveFocus();
    }

    Component.onDestruction: {
        const cur = root.useKit && root.kitItem && root.kitItem.currentText !== undefined
            ? String(root.kitItem.currentText)
            : input.text;
        if (!root.secret && value !== cur)
            editingFinished(cur);
    }

    kitName: "TextFieldRow"
    plainHeight: (rowLayout.implicitHeight + Tokens.padding.medium + Math.max(0, Tokens.padding.large - input.verticalPadding) * 2)

    RowLayout {
        id: rowLayout

        visible: !root.useKit
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        spacing: Tokens.spacing.medium

        RowWords {
            id: words

            readonly property bool wrong: input.isError && root.errorText !== ""

            subtext: root.subtext && words.wrong ? root.errorText : root.subtext
            subLabel.color: words.wrong ? Colours.palette.error : Colours.palette.onSurfaceVariant
            subLabel.animate: root.errorText !== ""
        }

        StyledTextField {
            id: input

            Layout.preferredWidth: root.smallField ? Tokens.sizes.nexus.smallTextFieldWidth : Tokens.sizes.nexus.textFieldWidth
            Layout.maximumWidth: root.width / 2
            Layout.alignment: Qt.AlignVCenter
            verticalPadding: Tokens.padding.small

            text: root.value
            echoMode: root.secret ? TextInput.Password : TextInput.Normal
            inputMethodHints: root.secret ? Qt.ImhSensitiveData | Qt.ImhNoPredictiveText : Qt.ImhNone

            onTextEdited: root.valueEdited(text)
            onEditingFinished: root.editingFinished(text)
            onAccepted: root.accepted(text)
        }
    }
}
