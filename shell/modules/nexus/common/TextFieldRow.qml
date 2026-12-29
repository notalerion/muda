pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

ConnectedRect {
    id: root

    property alias label: label.text
    property string subtext
    property string value
    property alias placeholderText: input.placeholderText
    property string errorText
    property alias maximumLength: input.maximumLength
    property alias validate: input.validate
    property alias validator: input.validator
    property bool smallField
    readonly property alias field: input

    readonly property url kitUrl: SettingsKit.componentUrl("TextFieldRow")
    readonly property bool useKit: kitUrl.toString() !== "" && kitLoader.status !== Loader.Error

    signal valueEdited(value: string)
    signal editingFinished(value: string)

    function clear(): void {
        input.clear();
        if (kitLoader.item && typeof kitLoader.item.clear === "function")
            kitLoader.item.clear();
    }

    Component.onDestruction: {
        const cur = root.useKit && kitLoader.item && kitLoader.item.currentText !== undefined
            ? String(kitLoader.item.currentText)
            : input.text;
        if (value !== cur)
            editingFinished(cur);
    }

    useKitChrome: root.useKit
    Layout.fillWidth: true
    implicitHeight: root.useKit
        ? kitLoader.implicitHeight
        : (rowLayout.implicitHeight + Tokens.padding.medium + Math.max(0, Tokens.padding.large - input.verticalPadding) * 2)

    Loader {
        id: kitLoader

        anchors.fill: parent
        active: root.kitUrl.toString() !== ""
        visible: root.useKit
        source: root.kitUrl
        onLoaded: {
            if (!kitLoader.item)
                return;
            kitLoader.item.control = root;
        }

        Binding {
            target: kitLoader.item
            property: "kit"
            value: SettingsKit.kit
            when: kitLoader.item !== null
        }

        Binding {
            target: kitLoader.item
            property: "tokens"
            value: SettingsKit.tokens
            when: kitLoader.item !== null
        }
    }

    RowLayout {
        id: rowLayout

        visible: !root.useKit
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        spacing: Tokens.spacing.medium

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                id: label

                Layout.fillWidth: true
                font: Tokens.font.body.small
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.subtext
                text: input.isError && root.errorText ? root.errorText : root.subtext
                color: input.isError && root.errorText ? Colours.palette.error : Colours.palette.onSurfaceVariant
                font: Tokens.font.label.small
                elide: Text.ElideRight
                animate: root.errorText
            }
        }

        StyledTextField {
            id: input

            Layout.preferredWidth: root.smallField ? Tokens.sizes.nexus.smallTextFieldWidth : Tokens.sizes.nexus.textFieldWidth
            Layout.maximumWidth: root.width / 2
            Layout.alignment: Qt.AlignVCenter
            verticalPadding: Tokens.padding.small

            text: root.value

            onTextEdited: root.valueEdited(text)
            onEditingFinished: root.editingFinished(text)
        }
    }
}
