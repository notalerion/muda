import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus

StyledSwitch {
    id: root

    property string subtext
    property string picture // of an app; a style may show it
    property alias first: bg.first
    property alias last: bg.last
    readonly property alias bg: bg

    readonly property url kitUrl: SettingsKit.componentUrl("ToggleRow")
    readonly property bool useKit: kitUrl.toString() !== "" && kitLoader.status !== Loader.Error

    Layout.fillWidth: true

    horizontalPadding: Tokens.padding.largeIncreased
    verticalPadding: Tokens.padding.medium
    font: Tokens.font.body.small

    implicitWidth: root.useKit ? kitLoader.implicitWidth : (implicitContentWidth + implicitIndicatorWidth + horizontalPadding * 2)
    implicitHeight: root.useKit ? kitLoader.implicitHeight : (Math.max(implicitContentHeight, implicitIndicatorHeight) + verticalPadding * 2)
    cLayer: 2

    indicator.visible: !root.useKit
    indicator.anchors.verticalCenter: verticalCenter
    indicator.anchors.right: right
    indicator.anchors.rightMargin: root.horizontalPadding

    onPressed: {
        if (!root.useKit)
            stateLayer.press(stateLayer.mouseX, stateLayer.mouseY);
    }

    function flip(event: KeyEvent): void {
        if (event.isAutoRepeat)
            return;
        root.toggle();
        root.toggled();
    }

    function turn(event: KeyEvent, on: bool): void {
        const takesArrows = root.useKit && Boolean(kitLoader.item?.arrows);
        event.accepted = takesArrows && root.checked !== on;
        if (event.accepted)
            root.flip(event);
    }

    Keys.onLeftPressed: event => root.turn(event, false)
    Keys.onRightPressed: event => root.turn(event, true)
    Keys.onReturnPressed: event => root.flip(event)
    Keys.onEnterPressed: event => root.flip(event)

    background: ConnectedRect {
        id: bg

        useKitChrome: root.useKit

        StateLayer {
            id: stateLayer

            visible: !root.useKit
            disabled: root.disabled
            manualPressOverride: root.pressed
            tab: false
        }

        FocusRing {
            anchors.fill: parent
            visible: root.visualFocus && !root.useKit
            around: bg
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

            Binding {
                target: kitLoader.item
                property: "strings"
                value: SettingsKit.strings
                when: kitLoader.item !== null
            }
        }
    }

    contentItem: Item {
        visible: !root.useKit
        anchors.left: parent.left
        anchors.right: root.indicator.left
        anchors.leftMargin: root.horizontalPadding
        anchors.rightMargin: Tokens.spacing.medium

        implicitWidth: column.implicitWidth
        implicitHeight: column.implicitHeight

        Column {
            id: column

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0

            StyledText {
                id: label

                anchors.left: parent.left
                anchors.right: parent.right

                text: root.text
                font: root.font
                elide: Text.ElideRight
            }

            StyledText {
                anchors.left: parent.left
                anchors.right: parent.right

                visible: root.subtext
                text: root.subtext
                color: Colours.palette.onSurfaceVariant
                font: Tokens.font.label.small
                elide: Text.ElideRight
            }
        }
    }
}
