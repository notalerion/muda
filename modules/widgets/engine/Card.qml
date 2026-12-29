// SPDX-License-Identifier: GPL-3.0-or-later
// The frame of a widget: ground, title, the "..." menu and its settings, which turn up in the place of the widget.
// A widget may have a ground and a title of its own: properties `ground` (two colours), `ink` and `heading` of its first item.
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    required property var engine
    required property string key
    property bool live: false
    property bool onDesktop: false
    property var trial: null
    property string screen: ""
    readonly property alias context: context
    readonly property var look: root.engine.look
    readonly property Item widget: loader.item
    property string page: "" // "", "menu" or "settings"
    property alias grip: grip

    width: root.look.cardWidth
    height: root.look.heightOf(context.size)

    Context {
        id: context

        engine: root.engine
        key: root.key
        trial: root.trial
        live: root.live && root.page === ""
        screen: root.screen
    }

    Rectangle {
        readonly property var own: root.widget?.ground ?? null

        anchors.fill: parent
        radius: root.look.radius
        color: root.look.card
        gradient: own ? sky : null
        border.width: root.look.cardLine.a > 0 ? 1 : 0
        border.color: own ? root.look.fade("#ffffff", 0.08) : root.look.cardLine

        Gradient {
            id: sky

            GradientStop {
                position: 0
                color: root.widget?.ground?.[0] ?? root.look.card
            }
            GradientStop {
                position: 1
                color: root.widget?.ground?.[1] ?? root.look.card
            }
        }
    }

    // Empty places of the card are not places of the board; the title is where it is taken
    MouseArea {
        id: grip

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: event => {
            if (event.button === Qt.RightButton && !root.trial)
                root.page = "menu";
        }
    }

    Item {
        id: head

        x: root.look.margin
        y: 10
        width: parent.width - 2 * x
        height: 24

        Image {
            id: colourful

            anchors.verticalCenter: parent.verticalCenter
            visible: !root.look.nothing && root.look.windows && status === Image.Ready && !root.widget?.ground
            width: visible ? 18 : 0
            height: 18
            source: root.look.windows && context.info?.icon ? "file://" + context.info.icon : ""
            sourceSize: Qt.size(36, 36)
            mipmap: true
        }

        Glyph {
            id: flat

            anchors.verticalCenter: parent.verticalCenter
            visible: !root.look.windows
            width: visible ? size : 0
            name: context.info?.symbol ?? ""
            size: root.look.nothing ? 14 : 18
            color: root.look.nothing ? root.look.sub : root.look.accent
        }

        Txt {
            anchors.verticalCenter: parent.verticalCenter
            x: colourful.width + flat.width + (colourful.width + flat.width > 0 ? 8 : 0)
            width: Math.min(implicitWidth, more.x - x - 4)
            title: true
            text: root.page === "settings" ? root.engine.tr("Settings") : root.widget?.heading || root.engine.tr(context.info?.name ?? "")
            color: root.widget?.ink ?? root.look.fg
        }

        Btn {
            id: more

            anchors.right: parent.right
            anchors.rightMargin: -6
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.trial
            icon: root.page === "" ? "more_horiz" : "close"
            hint: root.engine.tr("More options")
            ink: root.widget?.ink ?? root.look.fg
            onClicked: root.page = root.page === "" ? "menu" : ""
        }
    }

    Item {
        id: body

        anchors.fill: parent
        anchors.margins: root.look.margin
        anchors.topMargin: 40
        visible: root.page !== "settings"

        Loader {
            id: loader

            anchors.fill: parent
            onStatusChanged: {
                if (status === Loader.Error)
                    console.warn(`widgets: ${context.id} does not load`);
            }
        }

        Empty {
            visible: loader.status === Loader.Error
            icon: "extension"
            text: root.engine.tr("This widget has an error and cannot be shown")
        }
    }

    CardSettings {
        anchors.fill: body
        visible: root.page === "settings"
        card: root
    }

    CardMenu {
        visible: root.page === "menu"
        card: root
    }

    Component.onCompleted: loader.setSource(`file://${context.info.folder}/Widget.qml`, { w: context })
}
