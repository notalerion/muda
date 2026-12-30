// SPDX-License-Identifier: GPL-3.0-or-later
// The task manager in the look of the nothing style: black, dot-matrix numbers, red only for an alarm.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

FocusScope {
    id: main

    property var monitor: null
    property var win: null
    property bool dark: true

    readonly property color base: dark ? "#000000" : "#e9e9e9"
    readonly property color card: dark ? "#0e0e0e" : "#ffffff"
    readonly property color hover: dark ? "#1a1a1a" : "#dedede"
    readonly property color line: dark ? "#262626" : "#d0d0d0"
    readonly property color text: dark ? "#f2f2f2" : "#0b0b0b"
    readonly property color dim: dark ? "#8c8c8c" : "#666666"
    readonly property color dotOff: dark ? "#1c1c1c" : "#d6d6d6"
    readonly property color red: "#d71921"
    readonly property var heat: dark ? ["transparent", "#1c1c1c", "#333333", "#555555", "#d71921"] : ["transparent", "#dcdcdc", "#c4c4c4", "#a6a6a6", "#d71921"]

    // The fonts come with the style; without it these are missing and others stand in
    readonly property string fontFolder: `file://${Quickshell.shellDir}/../../prototype/profiles/styles/nothing/fonts`
    readonly property string dotFont: doto.status === FontLoader.Ready ? doto.name : monoFont
    readonly property string font: grotesk.status === FontLoader.Ready ? grotesk.name : "Noto Sans"
    readonly property string monoFont: spaceMono.status === FontLoader.Ready ? spaceMono.name : "Noto Sans Mono"

    FontLoader {
        id: doto

        source: `${main.fontFolder}/Doto[ROND,wght].ttf`
    }

    FontLoader {
        id: grotesk

        source: `${main.fontFolder}/SpaceGrotesk-Medium.otf`
    }

    FontLoader {
        id: spaceMono

        source: `${main.fontFolder}/SpaceMono-Regular.ttf`
    }

    // A focus scope hands the keys back to its field, so the field has to let go first
    function takeKeys(): void {
        search.release();
        main.forceActiveFocus();
    }

    focus: true
    Keys.onPressed: event => {
        const m = main.monitor;
        if (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_F)
            search.focusInput();
        else if (m.page === "processes" && event.key === Qt.Key_Delete)
            m.endSelected();
        else if (m.page === "processes" && event.key === Qt.Key_Down)
            m.move(1);
        else if (m.page === "processes" && event.key === Qt.Key_Up)
            m.move(-1);
        else
            return;
        event.accepted = true;
    }

    Rectangle {
        anchors.fill: parent
        color: main.base
    }

    Item {
        id: header

        width: parent.width
        height: 56

        MouseArea {
            anchors.fill: parent
            onPressed: main.win.startSystemMove()
            onDoubleClicked: Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.window.fullscreen({ mode = 'maximized' }))"])
        }

        Digits {
            x: 24
            anchors.verticalCenter: parent.verticalCenter
            ui: main
            size: 20
            font.capitalization: Font.AllUppercase
            text: main.monitor?.ownName ?? ""
        }

        Field {
            id: search

            visible: main.monitor?.page !== "performance" && main.monitor?.page !== "settings" && parent.width > 560
            ui: main
            anchors.verticalCenter: parent.verticalCenter
            x: parent.width - width - 116
            width: 240
            placeholder: main.monitor?.tr("Search") ?? ""
            onEdited: value => main.monitor.filter = value

            // Typing would break a binding on the text, and another page starts with an empty search
            Connections {
                target: main.monitor

                function onFilterChanged(): void {
                    if (search.text !== main.monitor.filter)
                        search.text = main.monitor.filter;
                }

                function onPageChanged(): void {
                    main.takeKeys();
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Repeater {
                model: ["minimize", "close"]

                Rectangle {
                    id: caption

                    required property string modelData
                    readonly property color ink: modelData === "close" && captionMouse.containsMouse ? "#ffffff" : main.text

                    width: 32
                    height: 32
                    radius: 16
                    color: !captionMouse.containsMouse ? "transparent" : modelData === "close" ? main.red : main.hover
                    border.color: main.line

                    Rectangle {
                        anchors.centerIn: parent
                        width: 12
                        height: 1.5
                        color: caption.ink
                        rotation: caption.modelData === "close" ? 45 : 0
                    }

                    Rectangle {
                        visible: caption.modelData === "close"
                        anchors.centerIn: parent
                        width: 12
                        height: 1.5
                        color: caption.ink
                        rotation: -45
                    }

                    MouseArea {
                        id: captionMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: caption.modelData === "close" ? Qt.quit() : Quickshell.execDetached(["hyprctl", "eval", "require('hyprland.minimize').minimize()"])
                    }
                }
            }
        }
    }

    Item {
        id: tabs

        y: header.height
        width: parent.width
        height: 48

        Row {
            x: 24
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Repeater {
                model: main.monitor ? [...main.monitor.pages, "settings"] : []

                Pill {
                    required property string modelData

                    ui: main
                    text: main.monitor.pageTitle(modelData)
                    current: main.monitor.page === modelData
                    onClicked: main.monitor.page = modelData
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Pill {
                ui: main
                visible: main.monitor?.page === "processes"
                enabled: main.monitor?.canEnd ?? false
                text: main.monitor?.tr("End task") ?? ""
                onClicked: main.monitor.endSelected()
            }

            Pill {
                readonly property var entry: main.monitor?.startup.find(s => s.id === main.monitor.selectedStartup) ?? null

                ui: main
                visible: main.monitor?.page === "startup"
                enabled: entry !== null
                text: entry?.on === false ? main.monitor.tr("Enable") : main.monitor?.tr("Disable") ?? ""
                onClicked: main.monitor.setStartup(entry.id, !entry.on)
            }

            Pill {
                ui: main
                visible: main.monitor?.page === "services"
                text: main.width > 760 ? main.monitor?.tr("Open Services") ?? "" : main.monitor?.tr("Services") ?? ""
                onClicked: main.monitor.openServices()
            }

            Repeater {
                model: main.monitor?.page === "services" ? [["start", main.monitor.tr("Start")], ["stop", main.monitor.tr("Stop")], ["restart", main.monitor.tr("Restart")]] : []

                Pill {
                    required property var modelData
                    readonly property var unit: main.monitor.services.find(s => `${s.user ? "user" : "system"}|${s.name}` === main.monitor.selectedService) ?? null

                    ui: main
                    visible: main.width > 760
                    enabled: unit !== null && (modelData[0] === "start") !== (unit.state === "active")
                    text: modelData[1]
                    onClicked: main.monitor.service(modelData[0])
                }
            }
        }
    }

    Loader {
        y: header.height + tabs.height
        width: parent.width
        height: parent.height - y
        source: main.monitor ? ({ processes: "Processes.qml", performance: "Performance.qml", settings: "Settings.qml" })[main.monitor.page] ?? "Table.qml" : ""
        onLoaded: item.ui = main
    }

    Rectangle {
        readonly property string message: main.monitor?.notice ?? ""

        visible: message !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16
        width: Math.min(noticeText.implicitWidth + 40, parent.width - 32)
        height: 40
        radius: 20
        color: main.text
        onMessageChanged: gone.restart()

        Words {
            id: noticeText

            anchors.fill: parent
            anchors.margins: 11
            anchors.leftMargin: 20
            ui: main
            color: main.base
            text: parent.message
        }

        Timer {
            id: gone

            interval: 6000
            onTriggered: main.monitor.notice = ""
        }
    }

    // The question before something of the system or the session ends
    Rectangle {
        readonly property var asked: main.monitor?.asking ?? null

        id: question
        anchors.fill: parent
        visible: asked !== null
        color: "#99000000"

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onWheel: wheel => wheel.accepted = true
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(420, parent.width - 48)
            height: questionText.height + 112
            radius: 24
            color: main.card
            border.color: main.line

            Column {
                id: questionText

                x: 24
                y: 24
                width: parent.width - 48
                spacing: 10

                Words {
                    width: parent.width
                    ui: main
                    size: 18
                    wrapMode: Text.Wrap
                    text: main.monitor?.tr("Do you want to end %1?").arg(question.asked?.name ?? "") ?? ""
                }

                Words {
                    width: parent.width
                    ui: main
                    color: main.dim
                    wrapMode: Text.Wrap
                    text: question.asked?.system ? main.monitor.tr("It belongs to the system. Ending it can make the computer unstable or shut it down.") : main.monitor?.tr("Your session needs it. Ending it can close the desktop, and you lose what is not saved.") ?? ""
                }
            }

            Row {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 24
                spacing: 8

                Pill {
                    ui: main
                    text: main.monitor?.tr("Cancel") ?? ""
                    onClicked: main.monitor.asking = null
                }

                Pill {
                    ui: main
                    alarm: true
                    text: question.asked?.accept ?? ""
                    onClicked: main.monitor.end(question.asked)
                }
            }
        }
    }
}
