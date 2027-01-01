// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import Caelestia.I18n
import Caelestia.Scheme
import qs.modules.look
import qs.modules.nexus
import qs.modules.nexus.pages.styles
import qs.pieces
import qs.services
import qs.utils

// One question after the other. Each answer counts at once, so leaving on the way loses nothing.
Item {
    id: root

    required property var service
    readonly property var all: SettingsKit.services

    readonly property var every: [
        { id: "language", title: Tr.tr("Choose your language"), sub: Tr.tr("For menus and messages. Dates and numbers stay as they are; Settings changes them."), there: root.all.timelang.localeService },
        { id: "keyboard", title: Tr.tr("Is this the right keyboard layout?"), sub: Tr.tr("Try it in the box, or add another one."), there: true },
        { id: "network", asksPassword: true, title: Tr.tr("Let's connect you to a network"), sub: Tr.tr("With a cable there is nothing to do."), there: root.all.network.running },
        { id: "you", title: Tr.tr("Who is using this PC?"), sub: Tr.tr("Your name and picture on the sign-in screen and in Start."), there: root.all.accounts.state !== "missing" },
        { id: "style", title: Tr.tr("Choose your style"), sub: Tr.tr("It changes at once, so look around."), there: true },
        { id: "colour", title: Tr.tr("Pick your colors"), sub: Tr.tr("Dark or light, one color for what matters, and a wallpaper."), there: true },
        { id: "screens", title: Tr.tr("Set up your screens"), sub: Tr.tr("The size of everything, and which screen is the main one."), there: root.all.displays.list.length > 0 },
        { id: "programs", title: Tr.tr("Add the programs you need"), sub: Tr.tr("More can come later."), there: root.service.groups.length > 0 },
        { id: "privacy", title: Tr.tr("Choose your privacy level"), sub: Tr.tr("What this computer remembers and what programs may use."), there: true },
        { id: "ready", title: Tr.tr("You're all set"), sub: Tr.tr("All of this can be changed later in Settings."), there: true }
    ]
    readonly property var steps: root.every.filter(s => s.there && !(root.service.stored.answered ?? []).includes(s.id))
    property alias styles: bridge
    property string at: root.service.stored.step || "language"
    readonly property int number: {
        const place = id => root.every.findIndex(s => s.id === id);
        const nextThere = root.steps.findIndex(s => place(s.id) >= place(root.at));
        return nextThere < 0 ? root.steps.length - 1 : nextThere;
    }
    readonly property var step: root.steps[root.number]
    readonly property bool last: root.number === root.steps.length - 1

    readonly property bool online: !root.all.network.running || root.all.network.online

    function next(): void {
        body.item?.leave?.();
        root.go(1);
    }
    function keepAndGoBack(): void {
        root.forceActiveFocus();
        root.go(-1);
    }
    function go(by: int): void {
        const next = root.steps[root.number + by];
        if (!next)
            return root.service.finish();
        root.at = next.id;
        root.service.save({ step: next.id });
    }

    // By keyboard: Enter is "Next", Tab and the arrows go from one answer to the next
    function move(event: var, forward: bool): void {
        const next = (root.Window.activeFocusItem ?? root).nextItemInFocusChain(forward);
        event.accepted = true;
        next?.forceActiveFocus(Qt.TabFocusReason);
    }
    function enter(event: var): void {
        event.accepted = true;
        if (!event.isAutoRepeat)
            root.next();
    }

    focus: true
    Keys.onReturnPressed: event => root.enter(event)
    Keys.onEnterPressed: event => root.enter(event)
    Keys.onUpPressed: event => root.move(event, false)
    Keys.onLeftPressed: event => root.move(event, false)
    Keys.onDownPressed: event => root.move(event, true)
    Keys.onRightPressed: event => root.move(event, true)

    Connections {
        target: root.Window.window

        // In a long list what has the keyboard comes into sight
        function onActiveFocusItemChanged(): void {
            const item = root.Window.activeFocusItem;
            let list = item?.parent ?? null;
            while (list && list !== root && !(list instanceof Flickable))
                list = list.parent;
            if (!(list instanceof Flickable))
                return;
            const y = item.mapToItem(list.contentItem, 0, 0).y;
            if (y < list.contentY)
                list.contentY = Math.max(list.originY, y - 4);
            else if (y + item.height > list.contentY + list.height)
                list.contentY = y + item.height + 4 - list.height;
        }
    }

    Component.onCompleted: {
        root.forceActiveFocus();
        root.service.loadPrograms();
        root.all.timelang.loadLanguages();
        root.all.layouts.load();
        root.all.accounts.refresh();
    }

    StylesBridge {
        id: bridge
    }

    WayBack {
        can: root.number > 0
        form: root.step.asksPassword ? body.item as Item : null
        onBack: root.keepAndGoBack()
    }

    // Your desktop, and how far we are
    ClippingRectangle {
        id: side

        readonly property string wall: String(root.all.wallpaper?.currentStill || root.all.wallpaper?.stillOf(Wallpapers.current) || "").replace(/^file:\/\//, "")

        x: 16
        y: 16
        width: 316
        height: parent.height - 32
        radius: 8
        color: Look.card

        Image {
            anchors.fill: parent
            source: Paths.address(side.wall) || Quickshell.shellPath("assets/wallpaper.webp")
            sourceSize.height: side.height
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 140
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: "transparent"
                }
                GradientStop {
                    position: 1
                    color: "#b3000000"
                }
            }
        }
        LookText {
            x: 24
            anchors.bottom: bars.top
            anchors.bottomMargin: 10
            color: "#ffffff"
            font.pixelSize: 12
            text: Tr.tr("Step %1 of %2").arg(root.number + 1).arg(root.steps.length)
        }
        Row {
            id: bars

            x: 24
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 24
            spacing: 4

            Repeater {
                model: root.steps.length

                Rectangle {
                    required property int index

                    width: (side.width - 48 - 4 * (root.steps.length - 1)) / root.steps.length
                    height: 3
                    radius: 1.5
                    color: index <= root.number ? "#ffffff" : "#4dffffff"
                }
            }
        }
    }

    Item {
        anchors {
            left: side.right
            leftMargin: 44
            right: parent.right
            rightMargin: 44
            top: parent.top
            topMargin: 48
            bottom: parent.bottom
            bottomMargin: 36
        }

        Column {
            id: head

            width: parent.width
            spacing: 6

            LookText {
                width: parent.width
                text: root.step.title
                font.family: Look.titleFont
                font.pixelSize: Look.title
                font.weight: Font.DemiBold
            }
            LookText {
                width: parent.width
                soft: true
                text: root.step.sub
            }
        }

        Loader {
            id: body

            readonly property string wanted: root.step.id

            anchors {
                top: head.bottom
                topMargin: 20
                bottom: foot.top
                bottomMargin: 20
            }
            width: parent.width
            onWantedChanged: body.setSource(Qt.resolvedUrl(`steps/${body.wanted}.qml`), { start: root })
            onLoaded: {
                appear.restart();
                root.forceActiveFocus();
            }

            NumberAnimation {
                id: appear

                target: body.item
                property: "opacity"
                from: 0
                to: 1
                duration: Look.quick
            }
        }

        Item {
            id: foot

            anchors.bottom: parent.bottom
            width: parent.width
            height: Look.buttonHeight

            LookButton {
                visible: root.number > 0
                text: Tr.tr("Back")
                plain: true
                onClicked: root.keepAndGoBack()
            }
            Row {
                anchors.right: parent.right
                spacing: 8

                LookButton {
                    visible: !root.last && !body.item?.skipsWithNext
                    text: root.number === 0 ? Tr.tr("Skip everything") : Tr.tr("Skip")
                    plain: true
                    onClicked: root.number === 0 ? root.service.finish() : root.go(1)
                }
                LookButton {
                    primary: true
                    text: root.last ? Tr.tr("Start") : body.item?.nextText ?? Tr.tr("Next")
                    onClicked: root.next()
                }
            }
        }
    }
}
