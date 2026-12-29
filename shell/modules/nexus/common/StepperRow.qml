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
    property real value
    property real from: 0
    property real to: 99
    property real stepSize: 1

    readonly property url kitUrl: SettingsKit.componentUrl("StepperRow")
    readonly property bool useKit: kitUrl.toString() !== "" && kitLoader.status !== Loader.Error

    signal moved(value: real)

    useKitChrome: root.useKit
    Layout.fillWidth: true
    implicitHeight: root.useKit ? kitLoader.implicitHeight : (rowLayout.implicitHeight + rowLayout.anchors.margins * 2)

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
        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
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
                text: root.subtext
                color: Colours.palette.onSurfaceVariant
                font: Tokens.font.label.small
                elide: Text.ElideRight
            }
        }

        StyledSpinBox {
            from: root.from
            to: root.to
            stepSize: root.stepSize
            value: root.value
            cLayer: 2
            onValueModified: root.moved(value)
        }
    }
}
