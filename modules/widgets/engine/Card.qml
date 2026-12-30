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
    property string dress: "card" // or "glass" (lets the wallpaper through) or "bare" (no ground, no title)
    property var wears: undefined // the effect chosen (kit/Effect.qml); without a choice, the one of the widget
    readonly property string effect: root.page !== "" ? "" : root.wears ?? context.info?.effect ?? ""
    property real zoom: 1
    // The same in every style: neither ground nor title, and measures of its own
    readonly property bool free: context.info?.free === true
    readonly property bool bare: (root.free || root.dress === "bare") && root.page === ""
    readonly property size full: root.grid > 0 ? Qt.size(context.info.width * root.unit, context.info.height * root.unit) : root.engine.measure(context.id, context.size)
    // Pixel art ("grid" in widget.json): one pixel of the drawing is a whole number of pixels of the screen, at any size
    readonly property int grid: context.info?.grid ?? 0
    readonly property real unit: {
        const wanted = root.grid * root.zoom * Screen.devicePixelRatio;
        return Math.max(1, root.trial ? Math.floor(wanted) : Math.round(wanted)) / Screen.devicePixelRatio;
    }
    readonly property real shownWidth: Math.round(root.width * root.scale)
    readonly property real shownHeight: Math.round(root.height * root.scale)

    width: root.free && root.page !== "" ? Math.max(300, root.full.width) : root.full.width
    height: root.free && root.page !== "" ? Math.max(304, root.full.height) : root.full.height
    transformOrigin: Item.TopLeft
    scale: root.grid > 0 ? 1 : root.zoom

    Context {
        id: context

        engine: root.engine
        key: root.key
        trial: root.trial
        live: root.live && root.page === ""
        unit: root.unit
        pixelScale: root.scale * Screen.devicePixelRatio
        screen: root.screen
    }

    Rectangle {
        readonly property var own: root.widget?.ground ?? null

        anchors.fill: parent
        visible: !root.bare
        opacity: root.dress === "glass" && root.page === "" ? 0.55 : 1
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
        visible: !root.bare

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
        anchors.margins: root.free && root.bare ? 0 : root.look.margin
        anchors.topMargin: root.free && root.bare ? 0 : root.bare ? root.look.margin : 40
        visible: root.page !== "settings"

        // The effect sees a little more than the widget: what hangs over its edge - a tail, a drip, a shadow - would be cut off
        Item {
            id: canvas

            readonly property bool drawn: (root.bare && root.grid === 0) || root.effect !== ""
            readonly property int room: drawn && root.grid === 0 ? (root.free ? 40 : 12) : 0

            anchors.fill: parent
            anchors.margins: -canvas.room
            // Without a ground the letters need an edge on any wallpaper
            layer.enabled: canvas.drawn
            layer.smooth: root.grid === 0
            layer.textureSize: Qt.size(Math.ceil(width * root.scale), Math.ceil(height * root.scale))
            layer.effect: Effect {
                kind: root.effect
                live: root.live
                calm: Number(root.engine.services?.system?.motionScale ?? 1)
                shadow: root.bare && root.grid === 0 ? 0.55 : 0
                shade: (root.widget?.ink ? Qt.color(root.widget.ink).hslLightness > 0.5 : root.free ? context.settings.tone !== "black" : root.look.fg.hslLightness > 0.5) ? "#000000" : "#ffffff"
                size: Qt.vector2d(Math.max(1, width * root.scale), Math.max(1, height * root.scale))
            }

            Loader {
                id: loader

                x: canvas.room
                y: canvas.room
                width: root.grid > 0 ? context.info.width : body.width
                height: root.grid > 0 ? context.info.height : body.height
                transformOrigin: Item.TopLeft
                scale: root.grid > 0 ? root.unit : 1
                onStatusChanged: {
                    if (status === Loader.Error)
                        console.warn(`widgets: ${context.id} does not load`);
                }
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
