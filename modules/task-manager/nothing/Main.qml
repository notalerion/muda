// SPDX-License-Identifier: GPL-3.0-or-later
// The task manager in the look of the nothing style: black, dot-matrix numbers, red only for an alarm.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

FocusScope {
    id: main

    property var monitor: null
    readonly property string ownName: main.monitor?.tr("Monitor") ?? ""
    property var win: null
    property bool dark: true
    property var ramp: []

    readonly property color base: ramp[0] ?? (dark ? "#000000" : "#e9e9e9")
    readonly property color card: ramp[1] ?? (dark ? "#0e0e0e" : "#ffffff")
    readonly property color hover: ramp[2] ?? (dark ? "#1a1a1a" : "#dedede")
    readonly property color line: ramp[3] ?? (dark ? "#262626" : "#d0d0d0")
    readonly property color text: ramp[6] ?? (dark ? "#f2f2f2" : "#0b0b0b")
    readonly property color dim: ramp[5] ?? (dark ? "#8c8c8c" : "#666666")
    readonly property color dotOff: ramp[3] ?? (dark ? "#1c1c1c" : "#d6d6d6")
    readonly property color red: "#d71921"
    property string accent: ""
    readonly property color point: accent || red
    readonly property color quiet: ramp[4] ?? (dark ? "#4a4a4a" : "#a6a6a6")
    readonly property alias whole: form.whole
    readonly property var heat: ramp.length ? ["transparent", ramp[2], ramp[3], ramp[4], red] : dark ? ["transparent", "#1c1c1c", "#333333", "#555555", "#d71921"] : ["transparent", "#dcdcdc", "#c4c4c4", "#a6a6a6", "#d71921"]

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

    function takeKeys(): void {
        search.release();
        form.names.focus = false;
        main.forceActiveFocus();
    }

    Component.onCompleted: form.names.forceActiveFocus()

    focus: true
    Keys.onPressed: event => {
        const m = main.monitor;
        if (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_F)
            search.focusInput();
        else if (event.key === Qt.Key_Escape && m.asking)
            m.asking = null;
        else if (event.key === Qt.Key_Escape)
            Qt.quit();
        else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
            form.names.forceActiveFocus();
        else if (m.page === "processes" && event.key === Qt.Key_Delete)
            m.endSelected();
        else if (m.page === "processes" && event.key === Qt.Key_Down)
            m.move(1);
        else if (m.page === "processes" && event.key === Qt.Key_Up)
            m.move(-1);
        else if (form.typed(event))
            search.begin(event.text);
        else
            return;
        event.accepted = true;
    }

    Form {
        id: form

        anchors.fill: parent
        ui: main
        win: main.win
        tr: text => main.monitor?.tr(text) ?? text
        entries: main.monitor ? [...main.monitor.pages, "settings"].map(p => ({ id: p, word: main.monitor.pageTitle(p) })) : []
        current: main.monitor?.page ?? ""
        headline: main.monitor ? `${main.monitor.ownName} · ${main.monitor.pageTitle(main.monitor.page)}` : ""
        searches: !["performance", "settings"].includes(main.monitor?.page)
        onPicked: id => main.monitor.page = id
        onEntered: main.takeKeys()
        onSearchAsked: search.focusInput()
        onBackAsked: Qt.quit()

        tools: [
            Field {
                id: search

                visible: form.searches
                ui: main
                width: 240
                placeholder: main.monitor?.tr("Search") ?? ""
                onEdited: value => main.monitor.filter = value
                onAccepted: main.takeKeys()

                Connections {
                    target: main.monitor

                    function onFilterChanged(): void {
                        if (search.text !== main.monitor.filter)
                            search.text = main.monitor.filter;
                    }
                }
            },
            Pill {
                ui: main
                visible: main.monitor?.page === "processes"
                enabled: main.monitor?.canEnd ?? false
                text: main.monitor?.tr("End task") ?? ""
                onClicked: main.monitor.endSelected()
            },
            Pill {
                readonly property var entry: main.monitor?.startup.find(s => s.id === main.monitor.selectedStartup) ?? null

                ui: main
                visible: main.monitor?.page === "startup"
                enabled: entry !== null
                text: entry?.on === false ? main.monitor.tr("Enable") : main.monitor?.tr("Disable") ?? ""
                onClicked: main.monitor.setStartup(entry.id, !entry.on)
            },
            Pill {
                ui: main
                visible: main.monitor?.page === "services"
                text: main.monitor?.tr("Open Services") ?? ""
                onClicked: main.monitor.openServices()
            },
            Repeater {
                model: main.monitor?.page === "services" ? [["restart", main.monitor.tr("Restart")], ["stop", main.monitor.tr("Stop")], ["start", main.monitor.tr("Start")]] : []

                Pill {
                    required property var modelData
                    readonly property var unit: main.monitor.services.find(s => `${s.user ? "user" : "system"}|${s.name}` === main.monitor.selectedService) ?? null

                    ui: main
                    enabled: unit !== null && (modelData[0] === "start") !== (unit.state === "active")
                    text: modelData[1]
                    onClicked: main.monitor.service(modelData[0])
                }
            }
        ]

        Loader {
            anchors.fill: parent
            source: main.monitor ? ({ processes: "Processes.qml", performance: "Performance.qml", settings: "Settings.qml" })[main.monitor.page] ?? "Table.qml" : ""
            onLoaded: item.ui = main
        }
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
