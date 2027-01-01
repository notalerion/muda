pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import Caelestia.Config
import Caelestia.Scheme
import qs.pieces
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

KitRow {
    id: root

    property alias label: words.text
    property string subtext
    property alias value: value.text
    property var actions: [] // [{ text, main, bad, off, run }]
    property real level: -1 // 0 to 1: its part of a whole; a style may show it
    property string icon
    property color iconColour: Colours.palette.onSurfaceVariant
    property string picture
    property bool head
    property bool dim
    property Component leadingComponent: picture ? pictureComp : icon ? iconComp : null

    readonly property bool hasCustomLeading: root.leadingComponent !== null && root.leadingComponent !== iconComp

    bare: root.head && Boolean(SettingsKit.kit?.bareHead)
    kitName: "InfoRow"
    plainHeight: rowLayout.implicitHeight + rowLayout.anchors.margins * 2

    Component {
        id: iconComp

        MaterialIcon {
            text: root.icon
            color: root.iconColour
            fontStyle: Tokens.font.icon.small
        }
    }

    Component {
        id: pictureComp

        IconImage {
            implicitSize: 28
            source: root.picture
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

        RowWords {
            id: words

            subtext: root.subtext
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
            model: KeyedRows {
                objectProp: "text"
                rows: root.useKit ? [] : root.actions
            }

            TextButton {
                required property var modelData

                type: modelData.main ? TextButton.Filled : TextButton.Tonal
                text: modelData.text
                disabled: Boolean(modelData.off)
                onClicked: modelData.run()
            }
        }
    }
}
