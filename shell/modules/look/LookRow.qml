// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Caelestia.Config
import qs.components.controls

// A line to choose: icon, title, one line below, and a mark at the right
Rectangle {
    id: root

    property string title: ""
    property string sub: ""
    property string icon: ""
    property bool chosen: false
    // A box to tick instead of one of several
    property bool box: false
    property bool marks: true
    // A switch
    property bool toggle: false
    default property alias ending: extra.data

    readonly property bool picked: root.chosen && !root.box && !root.toggle

    signal clicked

    implicitHeight: Math.max(root.sub !== "" ? 56 : 44, words.implicitHeight + (Look.own ? 24 : 16))
    radius: Look.own ? Tokens.rounding.extraLarge : Look.small
    color: root.picked && Look.neutral ? Look.cardHover : root.picked ? Qt.alpha(Look.nothing ? Look.fg : Look.accent, 0.14) : area.containsMouse ? Look.cardHover : Look.card
    border.width: root.activeFocus ? 2 : 1
    border.color: root.activeFocus ? Look.fg : root.picked && !Look.neutral ? Look.button : Look.line
    activeFocusOnTab: true
    Keys.onSpacePressed: root.clicked()
    Keys.onReturnPressed: event => root.enter(event)
    Keys.onEnterPressed: event => root.enter(event)

    // On the line that is chosen already, or from a field in it, the page may take the key
    function enter(event: var): void {
        event.accepted = root.activeFocus && !root.picked;
        if (event.accepted && !event.isAutoRepeat)
            root.clicked();
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
    // Windows marks the chosen line of a list so
    Rectangle {
        visible: root.picked && Look.neutral
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: 16
        radius: 1.5
        color: Look.accent
    }
    LookIcon {
        id: picture

        visible: root.icon !== ""
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        name: root.icon
    }
    Column {
        id: words

        x: root.icon !== "" ? 50 : 16
        width: (extra.children.length > 0 ? extra.x : mark.visible ? mark.x : root.width) - x - 12
        anchors.verticalCenter: parent.verticalCenter

        LookText {
            width: parent.width
            text: root.title
            elide: Text.ElideRight
            maximumLineCount: 1
        }
        LookText {
            visible: root.sub !== ""
            width: parent.width
            soft: true
            text: root.sub
            font.pixelSize: Look.subText
            elide: Text.ElideRight
            maximumLineCount: 2
        }
    }
    Row {
        id: extra

        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
    }
    Rectangle {
        id: mark

        readonly property bool own: Look.own && root.toggle

        visible: root.marks && extra.children.length === 0 && (root.chosen || root.box || root.toggle || !Look.neutral)
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        width: mark.own ? ownSwitch.width : root.toggle ? 40 : 20
        height: mark.own ? ownSwitch.height : 20
        radius: root.toggle ? 10 : root.box ? (Look.windows ? 4 : 6) : 10
        color: root.chosen && !mark.own && !(root.picked && Look.neutral) ? Look.button : "transparent"
        border.width: root.chosen || mark.own ? 0 : 1
        border.color: Look.subfg

        // Caelestia's switch, only as a picture: the row takes the click
        Loader {
            id: ownSwitch

            active: mark.own
            enabled: false
            sourceComponent: StyledSwitch {
                checked: root.chosen
            }
        }
        LookIcon {
            anchors.centerIn: parent
            visible: root.chosen && !root.toggle
            name: "check"
            color: root.picked && Look.neutral ? Look.accent : Look.buttonFg
            size: root.picked && Look.neutral ? 18 : 12
        }
        Rectangle {
            visible: root.toggle && !mark.own
            x: root.chosen ? 24 : 4
            y: 4
            width: 12
            height: 12
            radius: 6
            color: root.chosen ? Look.buttonFg : Look.subfg

            Behavior on x {
                NumberAnimation {
                    duration: Look.quick
                }
            }
        }
    }
}
