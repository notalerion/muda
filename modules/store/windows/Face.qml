// SPDX-License-Identifier: GPL-3.0-or-later
// The store for the windows style, after the Microsoft Store of Windows 11 24H2: title bar 48 px with the
// search in the middle, rail 72 px with a word under each icon, cards on the backdrop.
// model: ../Store.qml. look: ../Look.qml.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "kit" as Kit
import "parts" as Parts

Parts.Skin {
    id: root

    readonly property color sheet: look.shade("content", "#4d3a3a3a", "#80ffffff")
    readonly property color card: look.shade("card", "#0dffffff", "#b3ffffff")
    readonly property color cardHover: look.shade("cardHover", "#15ffffff", "#80f9f9f9")
    readonly property color cardPressed: look.shade("card", "#08ffffff", "#4df9f9f9")
    readonly property color cardStroke: look.shade("cardLine", "#19000000", "#0f000000")
    readonly property color control: look.shade("control", "#0fffffff", "#b3ffffff")
    readonly property color controlHover: look.shade("cardHover", "#1affffff", "#80f9f9f9")
    readonly property color controlStroke: look.shade("stroke", "#18ffffff", "#1f000000")

    readonly property bool lists: ["library", "downloads", "mine"].includes(model?.page ?? "")
    property string details: ""            // what a program said when it failed
    property int large: -1                 // the picture shown over the window

    function menuAt(item: var, x: real, y: real, list: var): void {
        const at = item.mapToItem(root, x, y);
        flyout.entries = list;
        flyout.popup(at.x, at.y);
    }

    function takeKeys(): void {
        search.release();
        pages.forceActiveFocus();
    }

    // The title bar with the search in it is drawn here
    Binding {
        target: root.win
        property: "titleShown"
        value: false
    }

    focus: true
    Keys.onPressed: event => event.accepted = root.model.key(event, search.focusInput, text => {
        search.focusInput();
        search.text = text;
        root.model.search(text);
    })

    Parts.Mica {
        anchors.fill: parent
        ui: root
    }

    Connections {
        target: root.model

        function onTrailChanged(): void {
            root.large = -1;
        }
    }

    // --- Title bar, 48 px ---
    Kit.TitleBar {
        id: titleBar

        width: parent.width
        height: 48
        ui: root
        win: root.win
        tr: text => root.model?.tr(text) ?? text
        close: () => root.win.askClose()

        Parts.PushButton {
            id: backButton

            x: 6
            anchors.verticalCenter: parent.verticalCenter
            visible: root.model?.canBack ?? false
            ui: root
            flat: true
            bare: true
            glyph: "back"
            glyphSize: 14
            text: root.model?.tr("Back") ?? ""
            onClicked: root.model.back()
        }

        Image {
            x: backButton.visible ? 50 : 27
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            sourceSize: Qt.size(48, 48)
            mipmap: true
            source: Qt.resolvedUrl("icons/store.svg")
        }

        Kit.Words {
            visible: root.width >= 900
            x: 80
            anchors.verticalCenter: parent.verticalCenter
            ui: root
            text: root.model?.tr("Store") ?? ""
        }

        Parts.Field {
            id: search

            readonly property int start: root.width >= 900 ? 170 : 80

            ui: root
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(468, parent.width - start - 154)
            x: Math.max(start, Math.min(parent.width - 146 - width, Math.round((parent.width - width) / 2)))
            icon: "search"
            placeholder: root.model?.tr("Search programs, or what you want to do") ?? ""
            clearText: root.model?.tr("Clear the search") ?? ""
            onEdited: value => root.model.search(value)
            onAccepted: {
                root.takeKeys();
                results.item?.first();
                results.item?.forceActiveFocus();
            }

            // Typing would break a binding on the text
            Connections {
                target: root.model

                function onQueryChanged(): void {
                    if (search.text !== root.model.query)
                        search.text = root.model.query;
                }
            }
        }
    }

    // --- Rail, 72 px ---
    component Place: Item {
        id: place

        property string glyph: ""
        property string label: ""
        property string page: ""
        property string arg: ""
        property int amount: 0
        property bool working: false
        readonly property bool current: root.model?.page === page && (page !== "kind" || root.model.kind === arg)

        function use(): void {
            root.model.visit(page, arg);
        }

        width: 72
        height: 56 + (current ? 0 : (placeWords.lineCount - 1) * 12)
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: amount ? `${label}, ${amount}` : label
        Accessible.selected: current
        Accessible.onPressAction: use()
        Keys.onSpacePressed: use()
        Keys.onReturnPressed: use()
        Keys.onEnterPressed: use()

        Rectangle {
            anchors.fill: parent
            anchors.leftMargin: 4
            anchors.rightMargin: 4
            anchors.topMargin: 2
            anchors.bottomMargin: 2
            radius: 6
            color: place.current ? root.control : placeMouse.pressed ? root.pressed : placeMouse.containsMouse ? root.hover : "transparent"
            border.width: place.activeFocus ? 2 : 0
            border.color: root.text
        }

        Rectangle {
            x: 4
            anchors.verticalCenter: parent.verticalCenter
            width: 3
            height: place.current ? (placeMouse.pressed ? 14 : 24) : 0
            radius: 1.5
            color: root.accentColor

            Behavior on height {
                NumberAnimation {
                    duration: root.look.time(167)
                    easing.type: Easing.OutCubic
                }
            }
        }

        // The word goes away and the icon to the middle when it is open, as in the Store
        Glyph {
            anchors.horizontalCenter: parent.horizontalCenter
            y: place.current ? 18 : 9
            ui: root
            size: 20
            name: place.current ? `${place.glyph}-filled` : place.glyph
            color: place.current ? root.accentColor : root.text

            Behavior on y {
                NumberAnimation {
                    duration: root.look.time(167)
                    easing.type: Easing.OutCubic
                }
            }
        }

        Kit.Words {
            id: placeWords

            visible: !place.current
            wrapMode: Text.Wrap
            maximumLineCount: 2
            y: 34
            width: parent.width - 8
            x: 4
            horizontalAlignment: Text.AlignHCenter
            ui: root
            size: 10
            text: place.label
        }

        Rectangle {
            visible: place.amount > 0
            x: 42
            y: 5
            width: Math.max(16, amountWords.implicitWidth + 8)
            height: 16
            radius: 8
            color: root.accentColor

            Kit.Words {
                id: amountWords

                anchors.centerIn: parent
                ui: root
                size: 10
                color: root.accentInk
                text: place.amount
            }
        }

        Bar {
            visible: place.working
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 3
            width: 36
            ui: root
        }

        MouseArea {
            id: placeMouse

            anchors.fill: parent
            hoverEnabled: true
            onClicked: place.use()
        }
    }

    Flickable {
        id: rail

        y: titleBar.height
        width: 72
        height: lower.y - y
        clip: true
        contentHeight: upper.height
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: upper

            Place {
                glyph: "home"
                label: root.model?.tr("Home") ?? ""
                page: "home"
            }

            Repeater {
                model: root.model?.kinds ?? []

                Place {
                    required property var modelData

                    glyph: ["popular", "browsers", "talk", "create", "work", "code", "media", "tools"].includes(modelData.id) ? modelData.id : "program"
                    label: modelData.name
                    page: "kind"
                    arg: modelData.id
                }
            }
        }
    }

    Column {
        id: lower

        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6

        Place {
            glyph: "downloads"
            label: root.model?.tr("Downloads") ?? ""
            page: "downloads"
            amount: root.model?.busyCount ?? 0
            working: amount > 0
        }
        Place {
            glyph: "library"
            label: root.model?.tr("Library") ?? ""
            page: "library"
            amount: root.model?.updatesCount ?? 0
        }
        Place {
            glyph: "mine"
            label: root.model?.tr("My apps") ?? ""
            page: "mine"
        }
    }

    // --- Pages ---
    Rectangle {
        id: pages

        x: 72
        y: titleBar.height
        width: parent.width - x
        height: parent.height - y
        topLeftRadius: 8
        clip: true
        color: root.sheet
        activeFocusOnTab: false

        // The system has to be updated before anything can be installed
        Rectangle {
            id: older

            readonly property var job: root.model.allUpdate

            visible: root.model?.tooOld ?? false
            x: 28
            y: visible ? 14 : 0
            width: parent.width - 56
            height: visible ? 52 : 0
            radius: 6
            color: root.warnBack
            border.color: root.cardStroke

            Glyph {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                ui: root
                name: "warning"
                color: root.warn
            }

            Kit.Words {
                x: 46
                width: (older.job ? parent.width : update.x) - x - 12
                anchors.verticalCenter: parent.verticalCenter
                ui: root
                size: 14
                text: older.job ? `${root.model.tr("All updates")}: ${root.model.jobText(older.job)}` : root.model?.tr("Update first, then you can install programs.") ?? ""
            }

            Parts.PushButton {
                id: update

                visible: !older.job
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                ui: root
                text: root.model?.tr("Update all") ?? ""
                onClicked: root.model.updateAll()
            }
        }

        Item {
            y: older.y + older.height
            width: parent.width
            height: parent.height - y

            // Something is on its way
            Bar {
                z: 1
                visible: root.model?.loading ?? false
                width: parent.width
                ui: root
            }

            // Home stays where it was when one comes back to it
            Home {
                id: home

                anchors.fill: parent
                visible: root.model?.page === "home" && root.model.rows.length > 0
                ui: root
            }

            Loader {
                id: results

                anchors.fill: parent
                active: root.model?.page === "search" || root.model?.page === "kind"
                sourceComponent: Results {
                    ui: root
                }
            }

            Loader {
                anchors.fill: parent
                active: root.model?.page === "app"
                sourceComponent: AppPage {
                    ui: root
                    onEnlarge: index => root.large = index
                }
            }

            Loader {
                anchors.fill: parent
                active: root.lists
                sourceComponent: Lists {
                    ui: root
                }
            }

            Nothing {
                visible: root.model?.page === "home" && root.model.rows.length === 0
                anchors.centerIn: parent
                ui: root
                glyph: "home"
                text: root.model?.error ? root.model.tr("The store cannot be shown") : root.model?.tooOld ? root.model.tr("The programs come with the first updates") : root.model?.tr("Opening the store...") ?? ""
                more: root.model?.error || (root.model?.tooOld ? root.model.tr("This computer has no list of programs yet. Update all gets it.") : "")
            }
        }

        Parts.Notice {
            ui: root
            onDismissed: root.model.errorDetail = ""

            Parts.PushButton {
                visible: root.model.error !== "" && root.model.errorDetail !== ""
                ui: root
                flat: true
                text: root.model.tr("Show details")
                onClicked: root.details = root.model.errorDetail
            }

            Parts.PushButton {
                visible: root.model.needsRootCopy
                ui: root
                flat: true
                text: root.model.tr("Set up")
                onClicked: root.model.rootCopy()
            }

            Parts.PushButton {
                visible: root.model.error !== "" && !root.model.ready
                ui: root
                flat: true
                text: root.model.tr("Try again")
                onClicked: root.model.restart()
            }
        }
    }

    // --- A picture of the program, large ---
    Rectangle {
        id: viewer

        readonly property var list: root.model?.app?.pictures ?? []
        readonly property int at: list.findIndex(p => p.index === root.large)

        function turn(by: int): void {
            const next = list[at + by];
            if (next)
                root.large = next.index;
        }

        anchors.fill: parent
        visible: root.large >= 0
        onVisibleChanged: visible ? forceActiveFocus() : root.takeKeys()
        color: "#e0000000"
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Left)
                turn(-1);
            else if (event.key === Qt.Key_Right)
                turn(1);
            else if (event.key === Qt.Key_Escape || event.key === Qt.Key_Return || event.key === Qt.Key_Space)
                root.large = -1;
            event.accepted = true;
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onWheel: wheel => wheel.accepted = true
            onClicked: root.large = -1
        }

        Loader {
            anchors.fill: parent
            anchors.margins: 56
            active: viewer.visible

            sourceComponent: Shot {
                ui: root
                app: root.model.app?.id ?? ""
                index: root.large
                size: "large"
                fill: false
                backdrop: false
                color: "transparent"
                onIndexChanged: load()
            }
        }

        component Side: Parts.PushButton {
            anchors.verticalCenter: parent.verticalCenter
            width: 36
            height: 56
            ui: root
            bare: true
            glyph: "chevron-right"
        }

        Side {
            visible: viewer.at > 0
            x: 10
            rotation: 180
            text: root.model?.tr("Back") ?? ""
            onClicked: viewer.turn(-1)
        }

        Side {
            visible: viewer.at < viewer.list.length - 1
            x: parent.width - width - 10
            text: root.model?.tr("Next") ?? ""
            onClicked: viewer.turn(1)
        }

        Kit.Words {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 20
            width: Math.min(implicitWidth, parent.width - 40)
            ui: root
            size: 14
            color: "#ffffff"
            text: viewer.list[viewer.at]?.caption ?? ""
        }
    }

    // --- Questions ---
    Script {
        ui: root
        onShownChanged: if (!shown) root.takeKeys()
    }

    Ask {
        readonly property var asking: root.model?.asking ?? null

        ui: root
        shown: asking !== null
        title: asking?.title ?? ""
        words: asking?.body ?? ""
        accept: asking?.accept ?? ""
        risky: asking?.risky ?? false
        cancel: root.model?.tr("Cancel") ?? ""
        onAnswered: yes => root.model.answer(yes)
        onShownChanged: if (!shown) root.takeKeys()

        Tick {
            visible: (root.model?.asking?.option ?? "") !== ""
            width: parent.width
            ui: root
            on: root.model?.asking?.chosen ?? false
            text: root.model?.asking?.option ?? ""
            onToggled: root.model.choose(!on)
        }
    }

    Ask {
        ui: root
        wide: 620
        shown: root.details !== ""
        title: root.model?.tr("What the program said") ?? ""
        cancel: root.model?.tr("Close") ?? ""
        onAnswered: root.details = ""
        onShownChanged: if (!shown) root.takeKeys()

        Flickable {
            width: parent.width
            height: Math.min(280, contentHeight)
            contentHeight: said.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Kit.Words {
                id: said

                width: parent.width
                wrapMode: Text.WrapAnywhere
                ui: root
                font.family: root.look.monoFont
                text: root.details
            }
        }

        Parts.PushButton {
            ui: root
            glyph: "copy"
            text: root.model?.tr("Copy") ?? ""
            onClicked: root.model.copy(root.details)
        }
    }

    Parts.Flyout {
        id: flyout

        parent: root
        ui: root
        modal: true             // no hints of what is under it
        dim: false
    }
}
