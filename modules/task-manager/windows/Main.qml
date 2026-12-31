// SPDX-License-Identifier: GPL-3.0-or-later
// Task Manager of Windows 11. Sizes at 100 %, measured on captures of 24H2 (see ../README.md).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Skin {
    id: main

    readonly property var monitor: model
    readonly property color content: look.sheet
    readonly property color strip: dark ? look.content : look.sheet
    readonly property color line: Qt.alpha(look.text, 0.1)
    readonly property var shades: look.shades({
            field: ["card", "#2d2d2d", "#fbfcfd"],
            fieldInUse: ["content", "#1f1f1f", "#ffffff"],
            fieldLine: ["cardLine", "#3a3a3a", "#dfe3e6"],
            fieldFoot: ["dim", "#9a9a9a", "#868686"],
            scroll: ["dim", "#9b9b9b", "#8a8a8a"],
            graph: ["sheet", "#191919", "#ffffff"],
            smallGraph: ["card", "#292929", "#ffffff"],
            grid: ["cardLine", "#2a2a2a", "#f0f0f0"],
            graphEdge: ["stroke", "#4a4a4a", "#8a8a8a"],
            smallGraphEdge: ["stroke", "#303030", "#8a8a8a"],
            device: ["card", "#292929", "#f3f3f3"],
            chosen: ["cardHover", "#2f3b46", "#dfe8f5"],
            card: ["card", "#2b2b2b", "#fbfbfb"],
            box: ["control", "#343434", "#fefefe"],
            boxHover: ["control", "#3a3a3a", "#f6f6f6"],
            deviceText: ["text", "#e0e0e0", "#1a1a1a"],
            cellLine: ["line", "#1d1d1d", "#dfe3ea"]
        })
    readonly property var kinds: main.dark ? ({
            cpu: ["#41b8d5", "#2b8da3"], memory: ["#8b97f0", "#6171ba"], disk: ["#3fb0a2", "#257d73"], net: ["#f28bcb", "#a85a8c"], gpu: ["#b79be0", "#7d67a3"]
        }) : ({
            cpu: ["#117dbb", "#c0eaf8"], memory: ["#3a6fc4", "#c9e2ff"], disk: ["#4da60c", "#dcefcb"], net: ["#b83260", "#f6ccd9"], gpu: ["#8a3ffc", "#e2d3fb"]
        })

    Binding {
        target: main.model
        property: "programIcon"
        value: Qt.resolvedUrl("icons/program.svg")
    }

    property bool wide: false
    readonly property bool searchShown: ["processes", "services", "startup"].includes(main.monitor.page)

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
        else if (m.pressed(event.key))
            return void (event.accepted = true);
        else
            return;
        event.accepted = true;
    }

    // --- Title bar, 48 px ---
    TitleBar {
        id: titleBar

        width: parent.width
        height: 48
        ui: main
        win: main.win
        tr: text => main.monitor.tr(text)

        Image {
            x: 16
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            sourceSize: Qt.size(48, 48)
            mipmap: true
            source: main.monitor.ownIcon
        }

        Words {
            x: 58
            anchors.verticalCenter: parent.verticalCenter
            ui: main
            text: main.monitor.ownName
        }

        Field {
            id: search

            visible: main.searchShown
            ui: main
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(308, parent.width - 440)
            x: Math.max(150, Math.round((parent.width - width) / 2) - 24)
            icon: "search"
            placeholder: main.monitor.page === "processes" ? main.monitor.tr("Type a name or PID to search") : main.monitor.tr("Type a name to search")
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
    }

    // --- Navigation: 48 px, or 240 with names ---
    Item {
        id: nav

        y: titleBar.height
        width: main.wide ? 240 : 48
        height: parent.height - y
        clip: true

        Behavior on width {
            NumberAnimation {
                duration: main.time(160)
                easing.type: Easing.OutCubic
            }
        }

        component NavButton: Rectangle {
            id: button

            property string name: ""
            property string iconName: name
            property string label: ""
            readonly property bool current: main.monitor.page === name
            signal clicked

            x: 4
            width: nav.width - 8
            height: 36
            radius: 4
            color: current || navMouse.containsMouse && !navMouse.pressed ? main.hover : navMouse.pressed ? main.pressed : "transparent"

            Rectangle {
                visible: button.current
                y: navMouse.pressed ? 13 : 10
                width: 3
                height: parent.height - 2 * y
                radius: 1.5
                color: main.accentColor
            }

            Icon {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                size: 16
                name: button.iconName
                color: main.text
            }

            Words {
                x: 44
                anchors.verticalCenter: parent.verticalCenter
                visible: nav.width > 100
                ui: main
                size: 14
                text: button.label
            }

            MouseArea {
                id: navMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: button.clicked()
            }

            Loader {
                active: navMouse.containsMouse && !main.wide && button.label !== ""
                sourceComponent: Hint {
                    ui: main
                    text: button.label
                    shown: true
                    side: true
                }
            }
        }

        NavButton {
            y: 4
            width: 40
            iconName: "menu"
            label: main.wide ? main.monitor.tr("Close navigation") : main.monitor.tr("Open navigation")
            onClicked: main.wide = !main.wide
        }

        Repeater {
            model: main.monitor.pages

            NavButton {
                required property string modelData
                required property int index

                y: 44 + 40 * index
                name: modelData
                label: main.monitor.pageTitle(modelData)
                onClicked: main.monitor.page = modelData
            }
        }

        NavButton {
            y: nav.height - 42
            name: "settings"
            label: main.monitor.pageTitle("settings")
            onClicked: main.monitor.page = "settings"
        }
    }

    // --- Content with one round corner ---
    Rectangle {
        id: sheet

        anchors.left: nav.right
        anchors.top: titleBar.bottom
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        topLeftRadius: 8
        color: Qt.alpha(main.content, look.clear > 0 ? 0.35 : 1)
        border.width: 0

        Rectangle {
            id: commands

            width: parent.width
            height: 48
            topLeftRadius: 8
            color: main.strip

            Words {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                ui: main
                size: 14
                strong: true
                text: main.monitor.pageTitle(main.monitor.page)
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter

                Command {
                    ui: main
                    iconName: "new-task"
                    text: main.monitor.tr("Run new task")
                    visible: main.monitor.page !== "settings"
                    onClicked: main.askRun()
                }

                Rectangle {
                    visible: main.monitor.page !== "settings" && main.monitor.page !== "performance"
                    width: 1
                    height: 32
                    color: main.line
                }

                Command {
                    ui: main
                    visible: main.monitor.page === "processes"
                    enabled: main.monitor.canEnd
                    iconName: "prohibited"
                    text: main.monitor.tr("End task")
                    onClicked: main.monitor.endSelected()
                }

                Command {
                    ui: main
                    visible: main.monitor.page === "startup"
                    enabled: main.monitor.startupEntry?.on === false
                    iconName: "check"
                    text: main.monitor.tr("Enable")
                    onClicked: main.monitor.setStartup(main.monitor.selectedStartup, true)
                }

                Command {
                    ui: main
                    visible: main.monitor.page === "startup"
                    enabled: main.monitor.startupEntry?.on === true
                    iconName: "prohibited"
                    text: main.monitor.tr("Disable")
                    onClicked: main.monitor.setStartup(main.monitor.selectedStartup, false)
                }

                Command {
                    ui: main
                    visible: main.monitor.page === "processes"
                    width: 40
                    iconName: "more"
                    onClicked: moreMenu.open()
                }

                Command {
                    ui: main
                    visible: main.monitor.page === "services"
                    iconName: "services"
                    text: main.monitor.tr("Open Services")
                    onClicked: main.monitor.openServices()
                }

                Repeater {
                    model: main.monitor.page === "services" ? main.monitor.verbs : []

                    Command {
                        required property var modelData

                        ui: main
                        enabled: modelData.can
                        iconName: modelData.verb === "start" ? "play" : modelData.verb
                        text: modelData.word
                        onClicked: main.monitor.service(modelData.verb)
                    }
                }
            }

            TaskMenu {
                id: moreMenu

                ui: main
                y: 44
                x: parent.width - width - 8
                entries: [[main.monitor.byType ? main.monitor.tr("Do not group by type") : main.monitor.tr("Group by type"), () => main.monitor.byType = !main.monitor.byType], null, [main.monitor.tr("Expand all"), () => main.monitor.expandAll(true)], [main.monitor.tr("Collapse all"), () => main.monitor.expandAll(false)]]
            }

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: main.line
            }
        }

        Loader {
            anchors.top: commands.bottom
            anchors.bottom: parent.bottom
            width: parent.width
            source: `${main.monitor.page.replace(/^./, first => first.toUpperCase())}.qml`
            onLoaded: item.ui = main
        }

        // Dialogs and refusals
        Loader {
            active: main.monitor.error !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            sourceComponent: Notice {
                ui: main
            }
        }
    }

    function askRun(): void {
        question.ask({
            title: main.monitor.tr("Create new task"),
            body: main.monitor.tr("Type the name of a program or a command, and it opens for you."),
            prompt: main.monitor.tr("Open:"),
            answers: [[main.monitor.tr("OK"), typed => main.finish(() => main.monitor.runNew(typed))], [main.monitor.tr("Cancel"), () => main.finish()]]
        });
    }

    function finish(act = null): void {
        main.forceActiveFocus();
        act?.();
    }

    readonly property var ending: main.monitor.asking
    onEndingChanged: {
        if (!ending)
            return;
        question.ask({
            title: ending.title,
            body: ending.body,
            enter: 1,
            answers: [[ending.accept, () => main.finish(() => main.monitor.answer(true))], [main.monitor.tr("Cancel"), () => main.finish(() => main.monitor.answer(false))]]
        });
    }

    Question {
        id: question

        ui: main
    }
}
