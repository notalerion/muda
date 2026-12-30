// SPDX-License-Identifier: GPL-3.0-or-later
// From: ../nothing/Main.qml (what it does) and ../../services/default (the pieces, look of Caelestia)
// The task manager in the look of Caelestia: colours of the wallpaper, pills, joined rows.
// The pieces are those of modules/services/default, the sizes those of shell/modules/nexus.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "parts"

FocusScope {
    id: main

    property var monitor: null
    property var win: null
    property bool dark: true            // the palette says it itself
    readonly property alias look: look
    readonly property bool wide: width >= 860
    readonly property bool lists: monitor?.page !== "performance" && monitor?.page !== "settings"
    readonly property var symbols: ({ processes: "list_alt", performance: "speed", startup: "rocket_launch", services: "build", settings: "settings" })

    function takeKeys(): void {
        main.forceActiveFocus();
    }

    function say(text: string): string {
        return main.monitor?.tr(text) ?? "";
    }

    focus: true
    Keys.onPressed: event => {
        const m = main.monitor;
        const list = m.page === "processes";
        if (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_F)
            (main.wide ? search : low).take();
        else if (event.modifiers & Qt.ControlModifier && event.key >= Qt.Key_1 && event.key <= Qt.Key_4)
            m.page = m.pages[event.key - Qt.Key_1];
        else if (list && event.key === Qt.Key_Delete)
            m.endSelected();
        else if (list && event.key === Qt.Key_Down)
            m.move(1);
        else if (list && event.key === Qt.Key_Up)
            m.move(-1);
        else if (list && event.key === Qt.Key_Right && m.selectedRow?.canOpen && !m.selectedRow.open || list && event.key === Qt.Key_Left && m.selectedRow?.open)
            m.toggle(m.selected);
        else if (!list && page.item?.move && (event.key === Qt.Key_Down || event.key === Qt.Key_Up))
            page.item.move(event.key === Qt.Key_Down ? 1 : -1);
        else
            return;
        event.accepted = true;
    }

    Look {
        id: look

        style: "default"
        frame: main.win
    }

    Rectangle {
        anchors.fill: parent
        color: look.base
    }

    Item {
        id: header

        x: 16
        width: parent.width - 32
        height: 72

        MouseArea {
            anchors.fill: parent
            onPressed: main.win.startSystemMove()
        }

        Row {
            id: tabs

            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Repeater {
                model: main.monitor ? [...main.monitor.pages, "settings"] : []

                Press {
                    required property string modelData

                    look: main.look
                    icon: main.symbols[modelData]
                    text: main.wide && modelData !== "settings" || chosen ? main.monitor.pageTitle(modelData) : ""
                    says: main.monitor.pageTitle(modelData)
                    chosen: main.monitor.page === modelData
                    onClicked: main.monitor.page = modelData
                }
            }
        }

        Find {
            id: search

            visible: main.lists && main.wide
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: close.left
            anchors.rightMargin: 8
            width: Math.min(260, close.x - tabs.width - 24)
        }

        Press {
            id: close

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            look: main.look
            icon: "close"
            says: main.say("Close")
            onClicked: Qt.quit()
        }
    }

    component Find: Search {
        implicitHeight: 40
        look: main.look
        hint: main.say("Search")
        text: main.monitor?.filter ?? ""
        onEdited: value => main.monitor.filter = value
        onLeave: main.takeKeys()
    }

    Connections {
        target: main.monitor

        function onPageChanged(): void {
            main.takeKeys();
        }

        function onAskingChanged(): void {
            if (!main.monitor.asking)
                main.takeKeys();
        }
    }

    Rectangle {
        id: sheet

        x: 12
        y: header.height
        width: parent.width - 24
        height: parent.height - y - 12
        radius: 24
        color: look.content

        // Search in a narrow window, and what can be done with the chosen row
        Item {
            id: bar

            readonly property bool acts: main.lists
            readonly property var entry: main.monitor?.startup.find(s => s.id === main.monitor.selectedStartup) ?? null
            readonly property var unit: main.monitor?.services.find(s => `${s.user ? "user" : "system"}|${s.name}` === main.monitor.selectedService) ?? null

            x: 16
            y: acts ? 12 : 0
            width: parent.width - 32
            height: acts ? 40 : 0
            visible: acts

            Words {
                visible: main.wide
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                look: main.look
                font.pixelSize: 22
                text: main.monitor?.pageTitle(main.monitor.page) ?? ""
            }

            Find {
                id: low

                visible: !main.wide
                width: parent.width - buttons.width - 8
            }

            Row {
                id: buttons

                anchors.right: parent.right
                spacing: 8

                Press {
                    look: main.look
                    visible: main.monitor?.page === "processes"
                    enabled: main.monitor?.canEnd ?? false
                    filled: true
                    text: main.say("End task")
                    onClicked: main.monitor.endSelected()
                }

                Press {
                    look: main.look
                    visible: main.monitor?.page === "startup"
                    enabled: bar.entry !== null
                    tonal: true
                    text: bar.entry?.on === false ? main.say("Enable") : main.say("Disable")
                    onClicked: main.monitor.setStartup(bar.entry.id, !bar.entry.on)
                }

                Repeater {
                    model: main.monitor?.page === "services" ? [["start", main.say("Start"), "play_arrow"], ["stop", main.say("Stop"), "stop"], ["restart", main.say("Restart"), "refresh"]] : []

                    Press {
                        required property var modelData

                        look: main.look
                        tonal: true
                        icon: modelData[2]
                        text: main.wide ? modelData[1] : ""
                        says: modelData[1]
                        enabled: bar.unit !== null && (modelData[0] === "start") !== (bar.unit.state === "active")
                        onClicked: main.monitor.service(modelData[0])
                    }
                }

                Press {
                    look: main.look
                    visible: main.monitor?.page === "services"
                    icon: "open_in_new"
                    text: main.wide ? main.say("Open Services") : ""
                    says: main.say("Open Services")
                    onClicked: main.monitor.openServices()
                }
            }
        }

        Loader {
            id: page

            anchors.fill: parent
            anchors.topMargin: bar.y + bar.height
            source: main.monitor ? ({ processes: "Processes.qml", performance: "Performance.qml", settings: "Settings.qml" })[main.monitor.page] ?? "Table.qml" : ""
            onLoaded: item.ui = main
        }
    }

    // A toast of Caelestia
    Rectangle {
        id: note

        readonly property string message: main.monitor?.notice ?? ""

        visible: message !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        width: Math.min(noteText.implicitWidth + 40, parent.width - 48)
        height: 48
        radius: 16
        color: look.tone("inverseSurface", "#e0e3e8", "#2d3135")
        onMessageChanged: gone.restart()

        Words {
            id: noteText

            x: 20
            width: parent.width - 40
            anchors.verticalCenter: parent.verticalCenter
            look: main.look
            color: look.tone("inverseOnSurface", "#2d3135", "#eff1f6")
            text: note.message
        }

        Timer {
            id: gone

            interval: 6000
            onTriggered: main.monitor.notice = ""
        }
    }

    // The question of modules/services, which speaks of title, body and answer()
    Ask {
        anchors.fill: parent
        look: main.look
        model: QtObject {
            readonly property var asked: main.monitor?.asking ?? null
            readonly property var asking: asked === null ? null : {
                title: main.say("Do you want to end %1?").arg(asked.name),
                body: asked.system ? main.say("It belongs to the system. Ending it can make the computer unstable or shut it down.") : main.say("Your session needs it. Ending it can close the desktop, and you lose what is not saved."),
                accept: asked.accept
            }

            function tr(text: string): string {
                return main.say(text);
            }

            function answer(yes: bool): void {
                if (yes && asked)
                    main.monitor.end(asked);
                else
                    main.monitor.asking = null;
            }
        }
    }
}
