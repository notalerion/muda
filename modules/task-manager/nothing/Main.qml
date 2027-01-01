// SPDX-License-Identifier: GPL-3.0-or-later
// The task manager in the look of the nothing style: black, dot-matrix numbers, red only for an alarm.
pragma ComponentBehavior: Bound

import QtQuick

Skin {
    id: main

    readonly property var monitor: model
    readonly property alias whole: form.whole
    readonly property var heat: ["transparent", ...(look.greys ? look.greys.split(" ").slice(2, 5) : dark ? ["#1c1c1c", "#333333", "#555555"] : ["#dcdcdc", "#c4c4c4", "#a6a6a6"]), red]

    Binding {
        target: main.model
        property: "ownName"
        value: main.model.tr("Monitor")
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
            m.answer(false);
        else if (event.key === Qt.Key_Escape)
            Qt.quit();
        else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
            form.names.forceActiveFocus();
        else if (m.pressed(event.key))
            return void (event.accepted = true);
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
        win: main.look.win
        tr: text => main.monitor.tr(text)
        entries: [...main.monitor.pages, "settings"].map(p => ({ id: p, word: main.monitor.pageTitle(p) }))
        current: main.monitor.page
        headline: `${main.monitor.ownName} · ${main.monitor.pageTitle(main.monitor.page)}`
        searches: !["performance", "settings"].includes(main.monitor.page)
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
                placeholder: main.monitor.tr("Search")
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
                visible: main.monitor.page === "processes"
                enabled: main.monitor.canEnd
                text: main.monitor.tr("End task")
                onClicked: main.monitor.endSelected()
            },
            Pill {
                ui: main
                visible: main.monitor.page === "startup"
                enabled: main.monitor.startupEntry !== null
                text: main.monitor.startupEntry?.on === false ? main.monitor.tr("Enable") : main.monitor.tr("Disable")
                onClicked: main.monitor.setStartup(main.monitor.selectedStartup, !main.monitor.startupEntry.on)
            },
            Pill {
                ui: main
                visible: main.monitor.page === "services"
                text: main.monitor.tr("Open Services")
                onClicked: main.monitor.openServices()
            },
            Repeater {
                model: main.monitor.page === "services" ? [...main.monitor.verbs].reverse() : []

                Pill {
                    required property var modelData

                    ui: main
                    enabled: main.monitor.canService(modelData.verb)
                    text: modelData.word
                    onClicked: main.monitor.service(modelData.verb)
                }
            }
        ]

        Loader {
            anchors.fill: parent
            source: ({ processes: "Processes.qml", performance: "Performance.qml", settings: "Settings.qml" })[main.monitor.page] ?? "Table.qml"
            onLoaded: item.ui = main
        }
    }

    Rectangle {
        readonly property string message: main.monitor.error

        visible: message !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16
        width: Math.min(noticeText.implicitWidth + 40, parent.width - 32)
        height: 40
        radius: 20
        color: main.text

        Words {
            id: noticeText

            anchors.fill: parent
            anchors.margins: 11
            anchors.leftMargin: 20
            ui: main
            color: main.base
            text: parent.message
        }
    }

    // The question before something of the system or the session ends
    Rectangle {
        readonly property var asked: main.monitor.asking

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
                    text: question.asked?.title ?? ""
                }

                Words {
                    width: parent.width
                    ui: main
                    color: main.dim
                    wrapMode: Text.Wrap
                    text: question.asked?.body ?? ""
                }
            }

            Row {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 24
                spacing: 8

                Pill {
                    ui: main
                    text: main.monitor.tr("Cancel")
                    onClicked: main.monitor.answer(false)
                }

                Pill {
                    ui: main
                    alarm: true
                    text: question.asked?.accept ?? ""
                    onClicked: main.monitor.answer(true)
                }
            }
        }
    }
}
