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
import qs.services

// One question after the other. Each answer counts at once, so leaving on the way loses nothing.
Item {
    id: root

    required property var service
    readonly property var all: SettingsKit.services

    readonly property var steps: [
        { id: "language", title: Tr.tr("Choose your language"), sub: Tr.tr("For menus, dates and numbers."), there: root.all.timelang.localeService },
        { id: "keyboard", title: Tr.tr("Is this the right keyboard layout?"), sub: Tr.tr("Try it in the box, or add another one."), there: true },
        { id: "network", title: Tr.tr("Let's connect you to a network"), sub: Tr.tr("With a cable there is nothing to do."), there: root.all.network.running },
        { id: "you", title: Tr.tr("Who is using this PC?"), sub: Tr.tr("Your name and picture on the sign-in screen and in Start."), there: root.all.accounts.state !== "missing" },
        { id: "style", title: Tr.tr("Choose your style"), sub: Tr.tr("It changes at once, so look around."), there: true },
        { id: "colour", title: Tr.tr("Pick your colors"), sub: Tr.tr("Dark or light, one color for what matters, and a wallpaper."), there: true },
        { id: "screens", title: Tr.tr("Set up your screens"), sub: Tr.tr("The size of everything, and which screen is the main one."), there: root.all.displays.list.length > 0 },
        { id: "programs", title: Tr.tr("Add the programs you need"), sub: Tr.tr("More can come later."), there: root.service.groups.length > 0 },
        { id: "privacy", title: Tr.tr("Choose your privacy level"), sub: Tr.tr("What this computer remembers and what programs may use."), there: true },
        { id: "ready", title: Tr.tr("You're all set"), sub: Tr.tr("All of this can be changed later in Settings."), there: true }
    ].filter(s => s.there && !(root.service.stored.answered ?? []).includes(s.id))
    property string at: root.service.stored.step || "language"
    readonly property int number: Math.max(0, root.steps.findIndex(s => s.id === root.at))
    readonly property var step: root.steps[root.number]
    readonly property bool last: root.number === root.steps.length - 1

    readonly property bool online: !root.all.network.running || root.all.network.online
    // "Next" installs what is ticked and goes on while it runs
    readonly property bool installs: root.step.id === "programs" && root.online && !root.service.installing && root.service.chosen.length > 0
    readonly property string programsText: root.service.error || (root.service.installing ? root.service.progress || Tr.tr("Installing...") : root.service.installed ? Tr.tr("Installed") : "")

    function next(): void {
        if (root.step.id === "privacy")
            root.all.diagnostics.heardAlone();
        if (root.installs)
            root.service.install();
        root.go(1);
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
        id: styles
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
            source: side.wall !== "" ? `file://${side.wall.split("/").map(encodeURIComponent).join("/")}` : Quickshell.shellPath("assets/wallpaper.webp")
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

            anchors {
                top: head.bottom
                topMargin: 20
                bottom: foot.top
                bottomMargin: 20
            }
            width: parent.width
            sourceComponent: ({
                    language: languageStep,
                    keyboard: keyboardStep,
                    network: networkStep,
                    you: youStep,
                    style: styleStep,
                    colour: colourStep,
                    screens: screensStep,
                    programs: programsStep,
                    privacy: privacyStep,
                    ready: readyStep
                })[root.step.id]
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
                onClicked: root.go(-1)
            }
            Row {
                anchors.right: parent.right
                spacing: 8

                LookButton {
                    visible: !root.last
                    text: root.number === 0 ? Tr.tr("Skip everything") : Tr.tr("Skip")
                    plain: true
                    onClicked: root.number === 0 ? root.service.finish() : root.go(1)
                }
                LookButton {
                    primary: true
                    text: root.last ? Tr.tr("Start") : root.installs ? Tr.tr("Install %1 and go on").arg(root.service.chosen.length) : Tr.tr("Next")
                    onClicked: root.next()
                }
            }
        }
    }

    component Rows: ListView {
        clip: true
        spacing: Look.windows ? 4 : 6
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
    }

    Component {
        id: languageStep

        Item {
            id: page

            readonly property var time: root.all.timelang
            readonly property string now: String(page.time.locale.LANG ?? "")
            readonly property var found: {
                const word = find.text.trim().toLowerCase();
                const list = [...new Set([...page.time.installed, ...page.time.available.filter(id => id.endsWith(".UTF-8"))])].map(id => ({
                            id,
                            name: page.time.languageName(id),
                            here: page.time.installed.includes(id)
                        }));
                return list.filter(l => word === "" ? l.here || /^(en_US|en_GB|es_ES|es_MX|pt_PT|pt_BR|fr_FR|de_DE|it_IT|nl_NL|pl_PL|ru_RU|uk_UA|tr_TR|ja_JP|ko_KR|zh_CN|ar_EG|hi_IN)\./.test(l.id) : `${l.name} ${l.id}`.toLowerCase().includes(word)).sort((a, b) => Number(b.id === page.now) - Number(a.id === page.now) || Number(b.here) - Number(a.here) || a.name.localeCompare(b.name));
            }

            LookField {
                id: find

                width: parent.width
                icon: "search"
                hint: Tr.tr("Find a language or country")
                keepsEnter: text !== ""
                onAccepted: {
                    if (text !== "")
                        input.nextItemInFocusChain().forceActiveFocus(Qt.TabFocusReason);
                }
            }
            Rows {
                anchors.fill: parent
                anchors.topMargin: find.height + 10
                anchors.bottomMargin: note.visible ? note.height + 8 : 0
                model: page.found

                delegate: LookRow {
                    required property var modelData

                    width: ListView.view.width
                    title: modelData.name
                    chosen: modelData.id === page.now
                    onClicked: page.time.setLanguage(modelData.id, null)
                }
            }
            LookText {
                id: note

                visible: text !== ""
                anchors.bottom: parent.bottom
                width: parent.width
                soft: true
                text: page.time.error || (page.time.signInAgain ? Tr.tr("Programs use it after you sign in again.") : "")
                color: page.time.error ? Look.bad : Look.subfg
            }
        }
    }

    Component {
        id: keyboardStep

        Item {
            id: page

            readonly property var layouts: root.all.layouts
            readonly property var found: {
                const word = find.text.trim().toLowerCase();
                const used = l => page.layouts.chosen.some(c => c.layout === l.layout && c.variant === l.variant);
                return page.layouts.all.filter(l => !used(l) && (word === "" ? l.variant === "" : `${l.name} ${l.layout}`.toLowerCase().includes(word)));
            }

            Column {
                id: top

                width: parent.width
                spacing: 6

                Repeater {
                    model: page.layouts.list

                    LookRow {
                        id: used

                        required property var modelData
                        required property int index

                        width: parent.width
                        title: modelData.name
                        sub: index === 0 ? Tr.tr("In use after signing in") : ""
                        chosen: index === 0
                        onClicked: page.layouts.first(used.index)

                        LookButton {
                            visible: page.layouts.list.length > 1
                            text: Tr.tr("Remove")
                            plain: true
                            onClicked: page.layouts.remove(used.index)
                        }
                    }
                }
                LookField {
                    width: parent.width
                    hint: Tr.tr("Write here to try it: ñ ç ß @ # €")
                }
                LookField {
                    id: find

                    width: parent.width
                    icon: "search"
                    hint: Tr.tr("Add another layout")
                    keepsEnter: text !== ""
                    onAccepted: {
                        if (text !== "")
                            input.nextItemInFocusChain().forceActiveFocus(Qt.TabFocusReason);
                    }
                }
            }
            Rows {
                anchors.fill: parent
                anchors.topMargin: top.height + 10
                model: page.found

                delegate: LookRow {
                    required property var modelData

                    width: ListView.view.width
                    marks: false
                    title: modelData.name
                    onClicked: page.layouts.add(modelData.layout, modelData.variant)
                }
            }
        }
    }

    Component {
        id: networkStep

        Item {
            id: page

            readonly property var net: root.all.network
            property string asked: ""

            Component.onCompleted: page.net.watch(true)
            Component.onDestruction: page.net.watch(false)

            LookText {
                id: state

                width: parent.width
                soft: true
                text: page.net.connected ? (page.net.type === "ethernet" ? Tr.tr("Connected by cable") : Tr.tr("Connected to %1").arg(page.net.ssid)) : !page.net.wifiAvailable ? Tr.tr("This computer has no Wi-Fi. Plug in a cable.") : page.net.wifiEnabled ? Tr.tr("Not connected") : Tr.tr("Wi-Fi is off")
            }
            LookButton {
                visible: page.net.wifiAvailable && !page.net.wifiEnabled
                anchors.top: state.bottom
                anchors.topMargin: 10
                text: Tr.tr("Turn on Wi-Fi")
                onClicked: page.net.setWifi(true)
            }
            Rows {
                anchors.fill: parent
                anchors.topMargin: state.height + 12
                model: page.net.networks

                delegate: LookRow {
                    id: near

                    required property var modelData
                    readonly property bool asks: page.asked === near.modelData.ssid
                    readonly property bool failed: page.net.connectErrorSsid === near.modelData.ssid && page.net.connectError !== ""

                    width: ListView.view.width
                    marks: near.modelData.active
                    chosen: near.modelData.active
                    title: near.modelData.ssid
                    sub: near.failed ? page.net.connectError : near.modelData.connecting ? Tr.tr("Connecting...") : near.modelData.active ? Tr.tr("Connected") : near.modelData.secured ? Tr.tr("Secured") : Tr.tr("Open: others nearby can read along")
                    onClicked: {
                        if (near.modelData.active)
                            return;
                        if (near.modelData.secured && !near.modelData.known && !near.modelData.enterprise)
                            page.asked = near.asks ? "" : near.modelData.ssid;
                        else
                            page.net.connect(near.modelData.ssid, "", true);
                    }

                    LookField {
                        id: word

                        visible: near.asks
                        implicitWidth: 220
                        secret: true
                        hint: Tr.tr("Password")
                        onVisibleChanged: {
                            if (visible)
                                input.forceActiveFocus();
                        }
                        onAccepted: join.clicked()
                    }
                    LookButton {
                        id: join

                        visible: near.asks
                        primary: true
                        text: Tr.tr("Connect")
                        onClicked: {
                            page.net.connect(near.modelData.ssid, word.text, true);
                            word.text = "";
                            page.asked = "";
                        }
                    }
                }
            }
        }
    }

    Component {
        id: youStep

        Item {
            id: page

            readonly property var people: root.all.accounts
            readonly property bool can: page.people.state === "on" && !page.people.busy
            property string picture: ""

            Connections {
                target: page.people

                function onChosen(path: string): void {
                    page.picture = `file://${path.split("/").map(encodeURIComponent).join("/")}`;
                }
            }

            Row {
                spacing: 32

                Item {
                    width: 220
                    height: 220

                    Rectangle {
                        anchors.fill: parent
                        visible: page.picture === ""
                        radius: width / 2
                        color: Look.card
                        border.width: 1
                        border.color: Look.fieldLine

                        LookIcon {
                            anchors.centerIn: parent
                            visible: UserPicture.source === ""
                            name: "person"
                            color: Look.subfg
                            size: 96
                        }
                    }
                    ClippingRectangle {
                        anchors.fill: parent
                        visible: page.picture === "" && UserPicture.source !== ""
                        radius: width / 2
                        color: "transparent"

                        Image {
                            anchors.fill: parent
                            source: UserPicture.source
                            sourceSize: Qt.size(440, 440)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                    }
                    Loader {
                        id: crop

                        readonly property string wanted: page.picture

                        anchors.fill: parent
                        active: wanted !== ""
                        source: page.people.cropper

                        Binding {
                            target: crop.item
                            property: "source"
                            value: crop.wanted
                        }
                        Binding {
                            target: crop.item
                            property: "shade"
                            value: Look.bg
                        }
                        Binding {
                            target: crop.item
                            property: "enabled"
                            value: page.picture !== ""
                        }
                    }
                }
                Column {
                    width: 360
                    spacing: 12

                    LookText {
                        text: Tr.tr("Name")
                    }
                    LookField {
                        id: name

                        width: parent.width
                        enabled: page.can
                        text: page.people.me?.fullName || page.people.me?.name || ""
                        onAccepted: page.people.setName(text.trim())
                        input.onEditingFinished: {
                            if (text.trim() !== "" && text.trim() !== (page.people.me?.fullName || page.people.me?.name))
                                page.people.setName(text.trim());
                        }
                    }
                    Row {
                        spacing: 8

                        LookButton {
                            visible: page.picture === ""
                            enabled: page.can
                            text: Tr.tr("Choose a picture")
                            onClicked: page.people.choosePicture()
                        }
                        LookButton {
                            visible: page.picture === "" && page.people.camera !== ""
                            enabled: page.can
                            text: Tr.tr("Take a photo")
                            onClicked: page.people.takePhoto()
                        }
                        LookButton {
                            visible: page.picture !== ""
                            primary: true
                            text: Tr.tr("Use this picture")
                            onClicked: crop.item.save(file => {
                                page.people.setPicture(file);
                                page.picture = "";
                            })
                        }
                        LookButton {
                            visible: page.picture !== ""
                            text: Tr.tr("Cancel")
                            onClicked: page.picture = ""
                        }
                    }
                    LookText {
                        width: parent.width
                        soft: true
                        text: page.picture !== "" ? Tr.tr("Drag to move, turn the wheel to zoom") : ""
                    }
                    LookText {
                        width: parent.width
                        color: Look.bad
                        text: Tr.tr(page.people.error)
                    }
                }
            }
        }
    }

    Component {
        id: styleStep

        Row {
            id: page

            readonly property string now: styles.activeProfile

            spacing: 14

            Repeater {
                model: [
                    { name: "none", file: "default", title: "Caelestia", sub: Tr.tr("Soft and round, takes its colors from your wallpaper") },
                    { name: "nothing", file: "nothing", title: "Nothing", sub: Tr.tr("Black, white, dots and one red") },
                    { name: "windows", file: "windows", title: "Windows", sub: Tr.tr("Taskbar, Start and windows where you know them") }
                ]

                Rectangle {
                    id: card

                    required property var modelData
                    readonly property bool chosen: card.modelData.name === (page.now || "none")

                    width: (parent.width - 28) / 3
                    height: page.height
                    radius: Look.radius
                    color: area.containsMouse ? Look.cardHover : Look.card
                    border.width: card.chosen ? 2 : 1
                    border.color: card.chosen ? Look.button : Look.fieldLine
                    activeFocusOnTab: true
                    Keys.onSpacePressed: styles.switchTo(card.modelData.name)
                    Keys.onReturnPressed: event => card.enter(event)
                    Keys.onEnterPressed: event => card.enter(event)

                    function enter(event: var): void {
                        event.accepted = !card.chosen;
                        if (!card.chosen && !event.isAutoRepeat)
                            styles.switchTo(card.modelData.name);
                    }

                    LookRing {}

                    // A tall part of the real desktop in that style
                    Image {
                        id: picture

                        x: 8
                        y: 8
                        width: parent.width - 16
                        height: parent.height - 122
                        source: Qt.resolvedUrl(`pictures/${card.modelData.file}.webp`)
                        sourceSize.height: 700
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    Column {
                        x: 14
                        anchors.top: picture.bottom
                        anchors.topMargin: 12
                        width: parent.width - 28
                        spacing: 4

                        LookText {
                            text: card.modelData.title
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                        }
                        LookText {
                            width: parent.width
                            soft: true
                            text: card.modelData.sub
                            font.pixelSize: 12
                        }
                    }
                    LookIcon {
                        visible: card.chosen
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 14
                        name: "check"
                        color: Look.button
                    }
                    MouseArea {
                        id: area

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: styles.switchTo(card.modelData.name)
                    }
                }
            }
        }
    }

    Component {
        id: colourStep

        Column {
            id: page

            readonly property var accent: root.all.accent
            readonly property bool styled: styles.activeProfile !== ""
            readonly property var walls: root.all.wallpaper
            readonly property var pictures: {
                const there = (page.walls?.collection ?? []).filter(w => w.isImage && (root.online || !w.offered));
                const some = (group, most) => there.filter(w => w.category === group).slice(0, most);
                return [...some("Landscapes", 6), ...some("Arcane", 1), ...some("Anime", 1)];
            }
            readonly property int dotSize: (SettingsKit.kit?.accentColors ?? []).length > 12 ? 36 : 44

            spacing: 14

            Row {
                width: parent.width
                spacing: 14

                Repeater {
                    model: [{ mode: "dark", text: Tr.tr("Dark") }, { mode: "light", text: Tr.tr("Light") }]

                    LookRow {
                        required property var modelData

                        width: (parent.width - 14) / 2
                        title: modelData.text
                        chosen: (modelData.mode === "dark") === Look.dark
                        onClicked: page.styled ? styles.setMode(modelData.mode) : Colours.setMode(modelData.mode === "light" ? ColoursImpl.Light : ColoursImpl.Dark)
                    }
                }
            }
            LookRow {
                visible: !page.styled
                width: parent.width
                title: Tr.tr("Colors from the wallpaper")
                sub: Tr.tr("This style makes its colors from your picture")
                chosen: true
            }
            LookText {
                visible: page.styled
                text: Tr.tr("Accent color")
            }
            Flow {
                visible: page.styled
                width: parent.width
                spacing: 10

                Repeater {
                    model: SettingsKit.kit?.accentColors ?? []

                    Rectangle {
                        id: dot

                        required property string modelData
                        readonly property bool chosen: Qt.colorEqual(dot.modelData, page.accent.value || "transparent")

                        width: page.dotSize
                        height: page.dotSize
                        radius: Look.windows ? 4 : page.dotSize / 2
                        color: dot.modelData
                        border.width: dot.chosen ? 3 : 0
                        border.color: Look.fg
                        activeFocusOnTab: true
                        Keys.onSpacePressed: page.accent.pick(dot.modelData)
                        Keys.onReturnPressed: event => dot.enter(event)
                        Keys.onEnterPressed: event => dot.enter(event)

                        function enter(event: var): void {
                            event.accepted = !dot.chosen;
                            if (!dot.chosen && !event.isAutoRepeat)
                                page.accent.pick(dot.modelData);
                        }

                        LookRing {}

                        LookIcon {
                            anchors.centerIn: parent
                            visible: dot.chosen
                            name: "check"
                            color: dot.color.hslLightness > 0.6 ? "#000000" : "#ffffff"
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: page.accent.pick(dot.modelData)
                        }
                    }
                }
            }
            Item {
                width: parent.width
                height: allWalls.height

                LookText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: page.walls?.trouble ? Tr.tr("The picture could not be downloaded") : Tr.tr("Wallpaper")
                }
                LookButton {
                    id: allWalls

                    anchors.right: parent.right
                    plain: true
                    text: Tr.tr("All")
                    onClicked: Hypr.dispatch('hl.dsp.event("muda-shell>>toggle>>wallpaper")')
                }
            }
            Grid {
                visible: page.pictures.length > 0
                columns: 4
                spacing: 8

                Repeater {
                    model: page.pictures

                    ClippingRectangle {
                        id: wall

                        required property var modelData
                        readonly property bool chosen: Wallpapers.current.endsWith(`/${wall.modelData.own[0]}`)
                        readonly property bool coming: page.walls.coming.includes(wall.modelData.path)
                        readonly property string still: page.walls.thumbOf(wall.modelData.path)

                        width: (page.width - 24) / 4
                        height: 72
                        radius: Look.small
                        color: Look.card
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: Tr.tr(wall.modelData.name)
                        Keys.onSpacePressed: wall.wear()
                        Keys.onReturnPressed: event => wall.enter(event)
                        Keys.onEnterPressed: event => wall.enter(event)

                        function wear(): void {
                            if (!wall.chosen && !wall.coming)
                                page.walls.wearBrought(wall.modelData.path);
                        }

                        function enter(event: var): void {
                            event.accepted = !wall.chosen;
                            if (!event.isAutoRepeat)
                                wall.wear();
                        }

                        Image {
                            anchors.fill: parent
                            source: wall.still !== "" ? `file://${wall.still.split("/").map(encodeURIComponent).join("/")}` : ""
                            sourceSize.width: 320
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            opacity: wall.coming ? 0.4 : wallArea.containsMouse ? 0.85 : 1
                        }
                        LookText {
                            anchors.centerIn: parent
                            visible: wall.coming
                            text: Tr.tr("Downloading...")
                            font.pixelSize: 12
                        }
                        Rectangle {
                            anchors.fill: parent
                            visible: wall.chosen || wall.activeFocus
                            radius: Look.small
                            color: "transparent"
                            border.width: 3
                            border.color: wall.activeFocus ? Look.fg : Look.button
                        }
                        MouseArea {
                            id: wallArea

                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: wall.wear()
                        }
                    }
                }
            }
        }
    }

    Component {
        id: screensStep

        Flickable {
            id: page

            readonly property var displays: root.all.displays

            contentHeight: rows.height
            clip: true

            Column {
                id: rows

                width: page.width
                spacing: 8

                LookRow {
                    visible: page.displays.asking
                    width: parent.width
                    title: Tr.tr("Can you read this?")
                    sub: Tr.tr("Back to before in %1 seconds").arg(page.displays.left)

                    LookButton {
                        primary: true
                        text: Tr.tr("Keep")
                        onClicked: page.displays.keep()
                    }
                    LookButton {
                        text: Tr.tr("Back")
                        onClicked: page.displays.revert()
                    }
                }
                Repeater {
                    model: page.displays.list

                    Rectangle {
                        id: screen

                        required property var modelData
                        readonly property bool main: page.displays.main === screen.modelData.name

                        width: parent.width
                        height: 104
                        radius: Look.small
                        color: Look.card
                        border.width: 1
                        border.color: Look.line

                        LookText {
                            x: 16
                            y: 10
                            text: screen.modelData.model || screen.modelData.name
                        }
                        LookText {
                            x: 16
                            y: 30
                            soft: true
                            font.pixelSize: 12
                            text: `${screen.modelData.width} × ${screen.modelData.height}, ${Math.round(screen.modelData.rate)} Hz`
                        }
                        LookButton {
                            visible: page.displays.list.length > 1
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            y: 10
                            primary: screen.main
                            text: screen.main ? Tr.tr("Main screen") : Tr.tr("Make it the main one")
                            onClicked: page.displays.setMain(screen.modelData.name)
                        }
                        Row {
                            x: 16
                            y: 60
                            spacing: 6

                            Repeater {
                                model: page.displays.scales(screen.modelData)

                                LookButton {
                                    required property var modelData

                                    implicitWidth: 64
                                    primary: Math.abs(modelData.value - screen.modelData.scale) < 0.005
                                    text: modelData.text
                                    onClicked: page.displays.pick(screen.modelData, "scale", modelData.value, screen.modelData.name)
                                }
                            }
                        }
                    }
                }
                LookText {
                    visible: ways.visible
                    topPadding: 8
                    text: Tr.tr("Desktops with several screens")
                }
                Loader {
                    id: ways

                    visible: page.displays.list.length > 1
                    active: visible
                    width: parent.width
                    source: `file://${styles.resolveShippedRoot()}/styles/windows/settings/pages/DesktopWays.qml`
                    onLoaded: item.picked.connect(value => root.all.multitasking.set("desktops", value))

                    Binding {
                        target: ways.item
                        property: "kit"
                        value: Look.kit ?? ({ fg: Look.fg, subfg: Look.subfg, accent: Look.accent, cardRadius: Look.small, cardHover: Look.cardHover, cardBorderColor: Look.fieldLine, fontFamily: Look.font, tr: text => Tr.tr(text) })
                    }
                    Binding {
                        target: ways.item
                        property: "value"
                        value: root.all.multitasking.get("desktops")
                    }
                }
            }
        }
    }

    Component {
        id: programsStep

        Item {
            id: page

            Flickable {
                anchors.fill: parent
                anchors.bottomMargin: action.height + 12
                contentHeight: groups.height
                clip: true

                Column {
                    id: groups

                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: root.service.groups

                        Column {
                            id: group

                            required property var modelData

                            width: parent.width
                            spacing: 6

                            LookText {
                                topPadding: 8
                                text: Tr.tr(group.modelData.name)
                                font.weight: Font.DemiBold
                            }
                            Grid {
                                width: parent.width
                                columns: 2
                                spacing: 6

                                Repeater {
                                    model: group.modelData.programs

                                    LookRow {
                                        required property var modelData

                                        width: (parent.width - 6) / 2
                                        box: true
                                        enabled: !modelData.installed && !modelData.coming && !root.service.installing
                                        opacity: enabled ? 1 : 0.55
                                        chosen: modelData.installed || modelData.coming || root.service.chosen.includes(modelData.package)
                                        title: modelData.name
                                        sub: modelData.installed ? Tr.tr("Installed") : modelData.coming ? Tr.tr("Chosen during the installation, comes by itself") : Tr.tr(modelData.about)
                                        onClicked: root.service.choose(modelData.package, !chosen)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            LookText {
                id: action

                anchors.bottom: parent.bottom
                width: parent.width
                soft: true
                font.pixelSize: 12
                maximumLineCount: 2
                elide: Text.ElideRight
                color: root.service.error ? Look.bad : Look.subfg
                text: root.programsText || (root.online ? Tr.tr("The whole system is brought up to date with them. You can go on meanwhile.") : Tr.tr("There is no internet, so nothing is installed now. You can add programs later."))
            }
        }
    }

    Component {
        id: privacyStep

        Column {
            id: page

            readonly property var privacy: root.all.privacy
            readonly property string now: !page.privacy.recent.on ? "strict" : page.privacy.recent.days > 0 && page.privacy.recent.days <= 30 ? "balanced" : "open"

            spacing: 8
            Component.onCompleted: {
                root.all.diagnostics.loadAlone();
                page.privacy.loadRecent();
                page.privacy.loadAccess();
            }

            function set(level: string): void {
                page.privacy.setRecent(level !== "strict");
                if (level !== "strict")
                    page.privacy.setRecentDays(level === "balanced" ? 30 : -1);
                for (const kind of ["camera", "microphone"])
                    page.privacy.setOff(kind, level === "strict");
            }

            Repeater {
                model: [
                    { id: "open", title: Tr.tr("Comfortable"), sub: Tr.tr("Files you opened are remembered. Programs ask for the camera and the microphone") },
                    { id: "balanced", title: Tr.tr("Balanced"), sub: Tr.tr("Files you opened are forgotten after 30 days. Programs ask for the camera and the microphone") },
                    { id: "strict", title: Tr.tr("Strict"), sub: Tr.tr("Nothing you open is remembered. No camera or microphone for programs that ask the desktop") }
                ]

                LookRow {
                    required property var modelData

                    width: parent.width
                    implicitHeight: 76
                    title: modelData.title
                    sub: modelData.sub
                    chosen: page.now === modelData.id
                    onClicked: page.set(modelData.id)
                }
            }
            Loader {
                width: parent.width
                active: root.all.diagnostics.aloneKnown
                sourceComponent: Column {
                    spacing: 8

                    LookRow {
                        width: parent.width
                        toggle: true
                        title: root.all.diagnostics.aloneTitle
                        chosen: root.all.diagnostics.sendsAlone
                        onClicked: root.all.diagnostics.setSendsAlone(!root.all.diagnostics.sendsAlone)
                    }
                    LookText {
                        width: parent.width
                        topPadding: 8
                        soft: true
                        font.pixelSize: 12
                        text: root.all.diagnostics.aloneText
                    }
                    LookText {
                        width: parent.width
                        visible: root.all.diagnostics.aloneLost
                        font.pixelSize: 12
                        text: root.all.diagnostics.message
                    }
                }
            }
        }
    }

    Component {
        id: readyStep

        Column {
            spacing: 8

            Repeater {
                model: [
                    { title: Tr.tr("Find anything"), sub: Tr.tr("Press the Super key and write") },
                    { title: Tr.tr("All shortcuts"), sub: Tr.tr("A list to look up and to change"), run: () => root.all.shortcuts.show() },
                    { title: Tr.tr("Settings"), sub: Tr.tr("Everything from here, and more"), run: () => root.all.session.openSettings("") }
                ]

                LookRow {
                    required property var modelData

                    width: parent.width
                    marks: false
                    title: modelData.title
                    sub: modelData.sub
                    onClicked: modelData.run?.()
                }
            }
            LookText {
                visible: root.programsText !== ""
                width: parent.width
                topPadding: 8
                soft: true
                font.pixelSize: 12
                maximumLineCount: 3
                elide: Text.ElideRight
                color: root.service.error ? Look.bad : Look.subfg
                text: Tr.tr("Programs: %1").arg(root.programsText)
            }
        }
    }
}
