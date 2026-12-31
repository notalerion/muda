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
    property alias value: value.text
    property var actions: [] // [{ text, bad, off, run }]
    property string icon
    property string kitName: "InfoRow"
    property color iconColour: Colours.palette.onSurfaceVariant
    property Component leadingComponent: icon ? iconComp : null

    readonly property bool hasCustomLeading: root.leadingComponent !== null && root.leadingComponent !== iconComp
    readonly property bool useKit: kitLoader.used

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

    KitLoader {
        id: kitLoader

        row: root
        name: root.kitName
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

        Repeater {
            model: root.useKit ? [] : root.actions

            TextButton {
                required property var modelData

                type: TextButton.Tonal
                text: modelData.text
                disabled: Boolean(modelData.off)
                onClicked: modelData.run()
            }
        }
    }
}
