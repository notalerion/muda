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
    property bool ticks: false
    property string picture // of an app; a style may show it
    property alias first: bg.first
    property alias last: bg.last
    readonly property alias bg: bg
    readonly property bool inset: Boolean((root.parent as GroupRows)?.joined)

    readonly property bool useKit: kitLoader.used

    Layout.fillWidth: true

    horizontalPadding: Tokens.padding.largeIncreased
    verticalPadding: Tokens.padding.medium
    font: Tokens.font.body.small

    implicitWidth: root.useKit ? kitLoader.implicitWidth : (implicitContentWidth + implicitIndicatorWidth + horizontalPadding * 2)
    implicitHeight: root.useKit ? kitLoader.implicitHeight : (Math.max(implicitContentHeight, implicitIndicatorHeight) + verticalPadding * 2)
    cLayer: 2

    indicator.visible: !root.useKit && !root.ticks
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

        first: (root.parent as GroupRows)?.firstRow === root
        last: (root.parent as GroupRows)?.lastRow === root
        inset: root.inset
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

        KitLoader {
            id: kitLoader

            row: root
            name: "ToggleRow"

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

        implicitWidth: words.implicitWidth
        implicitHeight: words.implicitHeight

        MaterialIcon {
            id: box

            anchors.verticalCenter: parent.verticalCenter
            visible: root.ticks
            text: root.checked ? "check_box" : "check_box_outline_blank"
            color: root.checked ? Colours.palette.primary : Colours.palette.onSurfaceVariant
            opacity: root.disabled ? 0.38 : 1
        }

        RowWords {
            id: words

            anchors.left: root.ticks ? box.right : parent.left
            anchors.leftMargin: root.ticks ? Tokens.spacing.medium : 0
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            subtext: root.subtext
        }
    }
}
