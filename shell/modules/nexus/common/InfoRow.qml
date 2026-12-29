pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

ConnectedRect {
    id: root

    property alias label: label.text
    property string subtext
    property alias value: value.text
    property string icon
    property color iconColour: Colours.palette.onSurfaceVariant
    property Component leadingComponent: icon ? iconComp : null

    readonly property bool hasCustomLeading: root.leadingComponent !== null && root.leadingComponent !== iconComp
    readonly property url kitUrl: SettingsKit.componentUrl("InfoRow")
    readonly property bool useKit: kitUrl.toString() !== "" && kitLoader.status !== Loader.Error

    useKitChrome: root.useKit
    Layout.fillWidth: true
    implicitHeight: root.useKit ? kitLoader.implicitHeight : (rowLayout.implicitHeight + rowLayout.anchors.margins * 2)

    Component {
        id: iconComp

        MaterialIcon {
            text: root.icon
            color: root.iconColour
            fontStyle: Tokens.font.icon.small
        }
    }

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

        Loader {
            visible: root.leadingComponent
            active: root.leadingComponent
            sourceComponent: root.leadingComponent
        }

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

        StyledText {
            id: value

            Layout.maximumWidth: root.width / 2
            horizontalAlignment: Text.AlignRight
            color: Colours.palette.onSurfaceVariant
            font: Tokens.font.body.small
            elide: Text.ElideRight
        }
    }
}
