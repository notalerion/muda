// SPDX-License-Identifier: GPL-3.0-or-later
// From: ../nothing/Main.qml (what it does) and ../../services/default (the pieces, look of Caelestia)
// The task manager in the look of Caelestia: colours of the wallpaper, pills, joined rows.
// The pieces are those of modules/services/default, the sizes those of shell/modules/nexus.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "parts"

FocusScope {
    id: main

    required property var model
    required property var look
    readonly property var monitor: model
    readonly property bool wide: width >= 860
    readonly property bool lists: monitor?.page !== "performance" && monitor?.page !== "settings"
    readonly property var symbols: ({ processes: "list_alt", performance: "speed", startup: "rocket_launch", services: "build", settings: "settings" })

    function takeKeys(): void {
        main.forceActiveFocus();
    }

    function say(text: string): string {
        return main.monitor.tr(text);
    }

    focus: true
    Keys.onPressed: event => {
        const m = main.monitor;
        const list = m.page === "processes";
        if (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_F)
            (main.wide ? search : low).take();
        else if (event.modifiers & Qt.ControlModifier && event.key >= Qt.Key_1 && event.key <= Qt.Key_4)
            m.page = m.pages[event.key - Qt.Key_1];
        else if (m.pressed(event.key))
            return void (event.accepted = true);
        else if (list && event.key === Qt.Key_Right && m.selectedRow?.canOpen && !m.selectedRow.open || list && event.key === Qt.Key_Left && m.selectedRow?.open)
            m.toggle(m.selected);
        else if (!list && page.item?.move && (event.key === Qt.Key_Down || event.key === Qt.Key_Up))
            page.item.move(event.key === Qt.Key_Down ? 1 : -1);
        else
            return;
        event.accepted = true;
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
            onPressed: main.look.win.startSystemMove()
        }

        Row {
            id: tabs

            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Repeater {
                model: [...main.monitor.pages, "settings"]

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
        text: main.monitor.filter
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
                text: main.monitor.pageTitle(main.monitor.page)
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
                    visible: main.monitor.page === "processes"
                    enabled: main.monitor.canEnd
                    filled: true
                    text: main.say("End task")
                    onClicked: main.monitor.endSelected()
                }

                Press {
                    look: main.look
                    visible: main.monitor.page === "startup"
                    enabled: main.monitor.startupEntry !== null
                    tonal: true
                    text: main.monitor.startupEntry?.on === false ? main.say("Enable") : main.say("Disable")
                    onClicked: main.monitor.setStartup(main.monitor.selectedStartup, !main.monitor.startupEntry.on)
                }

                Repeater {
                    model: main.monitor.page === "services" ? main.monitor.verbs : []

                    Press {
                        required property var modelData

                        look: main.look
                        tonal: true
                        icon: ({ start: "play_arrow", stop: "stop", restart: "refresh" })[modelData.verb]
                        text: main.wide ? modelData.word : ""
                        says: modelData.word
                        enabled: main.monitor.canService(modelData.verb)
                        onClicked: main.monitor.service(modelData.verb)
                    }
                }

                Press {
                    look: main.look
                    visible: main.monitor.page === "services"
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
            source: ({ processes: "Processes.qml", performance: "Performance.qml", settings: "Settings.qml" })[main.monitor.page] ?? "Table.qml"
            onLoaded: item.ui = main
        }
    }

    Note {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        look: main.look
        model: main.monitor
    }

    Ask {
        anchors.fill: parent
        look: main.look
        model: main.monitor
    }
}
