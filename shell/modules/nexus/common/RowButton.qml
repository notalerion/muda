pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus

ConnectedRect {
    id: root

    property alias icon: iconLabel.text
    property alias text: label.text
    property alias subtext: subLabel.text
    property string trailingIcon
    property alias disabled: stateLayer.disabled

    readonly property alias iconLabel: iconLabel
    readonly property alias label: label
    readonly property alias subLabel: subLabel

    readonly property url kitUrl: SettingsKit.componentUrl("RowButton")
    readonly property bool useKit: kitUrl.toString() !== "" && kitLoader.status !== Loader.Error

    signal clicked(event: MouseEvent)

    useKitChrome: root.useKit
    Layout.fillWidth: true
    implicitHeight: root.useKit ? kitLoader.implicitHeight : (row.implicitHeight + Tokens.padding.medium * 2)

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

    StateLayer {
        id: stateLayer

        visible: !root.useKit
        onClicked: e => root.clicked(e)
    }

    RowLayout {
        id: row

        visible: !root.useKit
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Tokens.padding.largeIncreased

        spacing: Tokens.spacing.medium
        opacity: root.disabled ? 0.5 : 1

        Behavior on opacity {
            Anim {}
        }

        MaterialIcon {
            id: iconLabel

            color: Colours.palette.onSurfaceVariant
            fontStyle: Tokens.font.icon.medium
            fill: 1
        }

        Column {
            id: column

            Layout.fillWidth: true
            spacing: 0

            StyledText {
                id: label

                anchors.left: parent.left
                anchors.right: parent.right

                font: Tokens.font.body.small
                elide: Text.ElideRight
            }

            StyledText {
                id: subLabel

                anchors.left: parent.left
                anchors.right: parent.right

                visible: text
                color: Colours.palette.onSurfaceVariant
                font: Tokens.font.label.small
                elide: Text.ElideRight
            }
        }

        Loader {
            asynchronous: true
            active: root.trailingIcon
            visible: active

            sourceComponent: MaterialIcon {
                text: root.trailingIcon
                color: Colours.palette.onSurfaceVariant
                fontStyle: Tokens.font.icon.medium
            }
        }
    }
}
