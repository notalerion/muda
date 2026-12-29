// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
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
        { id: "language", icon: "globe", title: Tr.tr("Hello"), sub: Tr.tr("Which language do you want to use?"), there: root.all.timelang.localeService },
        { id: "keyboard", icon: "keyboard", title: Tr.tr("Keyboard"), sub: Tr.tr("Is this the right layout? Try it in the box below."), there: true },
        { id: "network", icon: "wifi", title: Tr.tr("Internet"), sub: Tr.tr("Choose a network. A cable needs nothing."), there: root.all.network.running },
        { id: "you", icon: "person", title: Tr.tr("You"), sub: Tr.tr("The name and picture on the sign-in screen and in Start."), there: root.all.accounts.state !== "missing" },
        { id: "style", icon: "palette", title: Tr.tr("Style"), sub: Tr.tr("How everything looks. The change is real, so look around."), there: true },
        { id: "colour", icon: "palette", title: Tr.tr("Colour"), sub: Tr.tr("Dark or light, and one colour for what matters."), there: true },
        { id: "screens", icon: "monitor", title: Tr.tr("Screens"), sub: Tr.tr("Size of everything, and how desktops work with several screens."), there: root.all.displays.list.length > 0 },
        { id: "programs", icon: "apps", title: Tr.tr("Programs"), sub: Tr.tr("Tick what you need. More can come later."), there: root.service.groups.length > 0 },
        { id: "privacy", icon: "shield", title: Tr.tr("Privacy"), sub: Tr.tr("How much this computer remembers and what programs may use."), there: true },
        { id: "ready", icon: "check", title: Tr.tr("Ready"), sub: Tr.tr("All of this can be changed later in Settings."), there: true }
    ].filter(s => s.there)
    property string at: root.service.stored.step || "language"
    readonly property int number: Math.max(0, root.steps.findIndex(s => s.id === root.at))
    readonly property var step: root.steps[root.number]
    readonly property bool last: root.number === root.steps.length - 1

    function go(by: int): void {
        const next = root.steps[root.number + by];
        if (!next)
            return root.service.finish();
        root.at = next.id;
        root.service.save({ step: next.id });
    }

    Component.onCompleted: {
        root.service.loadPrograms();
        root.all.timelang.loadLanguages();
        root.all.layouts.load();
        root.all.accounts.refresh();
    }

    StylesBridge {
        id: styles
    }

    // Where we are: a rail with names in the default style, a picture in windows, a number in nothing
    Item {
        id: side

        width: 340
        height: parent.height

        Rectangle {
            visible: Look.style === "default"
            anchors.fill: parent
            anchors.margins: 16
            radius: 28
            color: Look.card
        }
        Rectangle {
            visible: Look.windows
            anchors.centerIn: parent
            width: 220
            height: 220
            radius: 110
            color: Qt.alpha(Look.accent, 0.12)
        }
        LookIcon {
            visible: Look.windows
            anchors.centerIn: parent
            name: root.step.icon
            color: Look.accent
            size: 110
        }
        Text {
            visible: Look.nothing
            x: 48
            y: 40
            text: String(root.number + 1).padStart(2, "0")
            color: Look.fg
            font.family: Look.titleFont
            font.pixelSize: 150
            font.weight: Font.Black
        }
        LookIcon {
            visible: Look.nothing
            x: 52
            y: 240
            name: root.step.icon
            size: 66
        }
        Column {
            visible: Look.style === "default"
            x: 32
            y: 44
            width: parent.width - 64
            spacing: 4

            Repeater {
                model: root.steps

                Rectangle {
                    id: stop

                    required property var modelData
                    required property int index
                    readonly property bool here: stop.index === root.number

                    width: parent.width
                    height: 48
                    radius: 24
                    color: stop.here ? Look.accent : "transparent"

                    LookIcon {
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        name: stop.index < root.number ? "check" : stop.modelData.icon
                        color: stop.here ? Look.accentFg : Look.subfg
                    }
                    LookText {
                        x: 54
                        anchors.verticalCenter: parent.verticalCenter
                        text: stop.modelData.id === "language" ? Tr.tr("Language") : stop.modelData.title
                        color: stop.here ? Look.accentFg : Look.fg
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.at = stop.modelData.id
                    }
                }
            }
        }
        // Dots of nothing, one for each question
        Row {
            visible: Look.nothing
            x: 52
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 48
            spacing: 7

            Repeater {
                model: root.steps.length

                Rectangle {
                    required property int index

                    width: 9
                    height: 9
                    radius: 5
                    color: index === root.number ? Look.accent : index < root.number ? Look.fg : Look.fieldLine
                }
            }
        }
    }

    Item {
        anchors {
            left: side.right
            leftMargin: 28
            right: parent.right
            rightMargin: 48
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
                font.weight: Look.nothing ? Font.Black : Look.windows ? Font.DemiBold : Font.Medium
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
            onLoaded: appear.restart()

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
                    text: root.last ? Tr.tr("Start") : Tr.tr("Next")
                    onClicked: root.go(1)
                }
            }
        }
    }

    component Rows: ListView {
        clip: true
        spacing: Look.windows ? 4 : 6
        boundsBehavior: Flickable.StopAtBounds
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
                        icon: "keyboard"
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
                    icon: near.modelData.secured ? "lock" : "wifi"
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
                    Loader {
                        id: crop

                        // Without a new picture it shows the one in use
                        readonly property string wanted: page.picture || UserPicture.source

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
                    { name: "none", file: "default", title: "Caelestia", sub: Tr.tr("Soft and round, takes its colours from your wallpaper") },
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
                        icon: modelData.mode === "dark" ? "night_light" : "brightness"
                        chosen: (modelData.mode === "dark") === Look.dark
                        onClicked: page.styled ? styles.setMode(modelData.mode) : Colours.setMode(modelData.mode === "light" ? ColoursImpl.Light : ColoursImpl.Dark)
                    }
                }
            }
            LookRow {
                visible: !page.styled
                width: parent.width
                title: Tr.tr("Colours from the wallpaper")
                sub: Tr.tr("This style makes its colours from your picture")
                icon: "photo_library"
                chosen: true
            }
            LookText {
                visible: page.styled
                text: Tr.tr("Colour")
            }
            Flow {
                visible: page.styled
                width: parent.width
                spacing: 10

                Repeater {
                    model: Look.kit?.accentColors ?? []

                    Rectangle {
                        id: dot

                        required property string modelData
                        readonly property bool chosen: Qt.colorEqual(dot.modelData, page.accent.value || "transparent")

                        width: 44
                        height: 44
                        radius: Look.windows ? 4 : 22
                        color: dot.modelData
                        border.width: dot.chosen ? 3 : 0
                        border.color: Look.fg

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

                        LookIcon {
                            x: 16
                            y: 18
                            name: "monitor"
                        }
                        LookText {
                            x: 50
                            y: 10
                            text: screen.modelData.model || screen.modelData.name
                        }
                        LookText {
                            x: 50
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
                            x: 50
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
                        value: Look.kit ?? ({ fg: Look.fg, subfg: Look.subfg, accent: Look.accent, cardRadius: Look.small, cardHover: Look.cardHover, cardBorderColor: Look.subfg, fontFamily: Look.font, tr: text => Tr.tr(text) })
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

                            Row {
                                topPadding: 8
                                spacing: 8

                                LookIcon {
                                    name: group.modelData.icon
                                    size: 16
                                    color: Look.subfg
                                }
                                LookText {
                                    text: Tr.tr(group.modelData.name)
                                }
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
                                        enabled: !modelData.installed && !root.service.installing
                                        opacity: enabled ? 1 : 0.55
                                        chosen: modelData.installed || root.service.chosen.includes(modelData.package)
                                        title: modelData.name
                                        sub: modelData.installed ? Tr.tr("Installed") : Tr.tr(modelData.about)
                                        onClicked: root.service.choose(modelData.package, !chosen)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Row {
                id: action

                anchors.bottom: parent.bottom
                spacing: 14

                LookButton {
                    enabled: !root.service.installing && root.service.chosen.length > 0
                    text: root.service.installing ? Tr.tr("Installing...") : Tr.tr("Install %1").arg(root.service.chosen.length)
                    onClicked: root.service.install()
                }
                LookText {
                    width: page.width - 180
                    anchors.verticalCenter: parent.verticalCenter
                    soft: true
                    font.pixelSize: 12
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: root.service.error ? Look.bad : Look.subfg
                    text: root.service.error || root.service.progress || (root.service.installed ? Tr.tr("Installed") : Tr.tr("The whole system is brought up to date with them. You can go on meanwhile."))
                }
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
                    { id: "open", icon: "history", title: Tr.tr("Comfortable"), sub: Tr.tr("Files you opened are remembered. Programs ask for the camera and the microphone") },
                    { id: "balanced", icon: "shield", title: Tr.tr("Balanced"), sub: Tr.tr("Files you opened are forgotten after 30 days. Programs ask for the camera and the microphone") },
                    { id: "strict", icon: "lock", title: Tr.tr("Strict"), sub: Tr.tr("Nothing you open is remembered. No camera or microphone for programs that ask the desktop") }
                ]

                LookRow {
                    required property var modelData

                    width: parent.width
                    implicitHeight: 76
                    icon: modelData.icon
                    title: modelData.title
                    sub: modelData.sub
                    chosen: page.now === modelData.id
                    onClicked: page.set(modelData.id)
                }
            }
            LookText {
                width: parent.width
                topPadding: 8
                soft: true
                font.pixelSize: 12
                text: Tr.tr("Muda itself sends nothing about you to anybody, whatever you choose.")
            }
        }
    }

    Component {
        id: readyStep

        Column {
            spacing: 8

            Repeater {
                model: [
                    { icon: "search", title: Tr.tr("Find anything"), sub: Tr.tr("Press the Super key and write") },
                    { icon: "keyboard", title: Tr.tr("All shortcuts"), sub: Tr.tr("A list to look up and to change"), run: () => root.all.shortcuts.show() },
                    { icon: "settings", title: Tr.tr("Settings"), sub: Tr.tr("Everything from here, and more"), run: () => root.all.session.openSettings("") }
                ]

                LookRow {
                    required property var modelData

                    width: parent.width
                    marks: false
                    icon: modelData.icon
                    title: modelData.title
                    sub: modelData.sub
                    onClicked: modelData.run?.()
                }
            }
        }
    }
}
