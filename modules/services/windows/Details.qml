// SPDX-License-Identifier: GPL-3.0-or-later
// Pane at the right: all about the selected service or port, with its buttons
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import QtQuick.Controls.Basic
import "../kit" as Kit

Rectangle {
    id: root

    property var ui: null
    property bool closable: false
    readonly property var model: ui.model
    readonly property var s: ui.service
    readonly property var p: ui.port
    readonly property var facts: model.facts(ui.chosen, s ? ["state", "since", "restarts", "cpu", "memory", "program", "pid", "scope", "kind", "vital"] : ["reach", "address", "service", "program", "pid"])
    signal closed

    color: ui.content
    Accessible.role: Accessible.Pane
    Accessible.name: s?.name ?? p?.name ?? ""

    component Fact: Item {
        id: fact

        property string label: ""
        property string value: ""
        property color ink: root.ui.text

        visible: value !== ""
        width: parent.width
        height: Math.max(20, words.height + 4)
        Accessible.role: Accessible.StaticText
        Accessible.name: `${label}: ${value}`

        Kit.Words {
            width: 104
            ui: root.ui
            color: root.ui.dim
            text: fact.label
        }

        Kit.Words {
            id: words

            x: 112
            width: parent.width - x
            ui: root.ui
            color: fact.ink
            wrapMode: Text.Wrap
            maximumLineCount: 3
            text: fact.value
        }
    }

    component Section: Kit.Words {
        ui: root.ui
        size: 14
        strong: true
        topPadding: 8
        bottomPadding: 2
        Accessible.role: Accessible.Heading
        Accessible.name: text
    }

    Rectangle {
        width: 1
        height: parent.height
        color: root.ui.line
    }

    MouseArea { // The list below it stays untouched
        anchors.fill: parent
        hoverEnabled: true
        onWheel: wheel => wheel.accepted = true
    }

    Flickable {
        id: flick

        anchors.fill: parent
        anchors.leftMargin: 1
        contentHeight: column.height + 32
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: Kit.Bar {
            ui: root.ui
        }

        Column {
            id: column

            x: 20
            y: 16
            width: flick.width - 40
            spacing: 6

            Item {
                width: parent.width
                height: Math.max(40, names.height)

                Image {
                    visible: root.s !== null
                    width: 32
                    height: 32
                    sourceSize: Qt.size(64, 64)
                    mipmap: true
                    source: root.s ? root.ui.pictureOf(root.s, true) : ""
                }

                Kit.Words {
                    id: number

                    visible: root.p !== null
                    ui: root.ui
                    size: 24
                    strong: true
                    text: root.p?.port ?? ""
                }

                Column {
                    id: names

                    x: root.p ? number.width + 12 : 44
                    width: parent.width - x - (closer.visible ? 36 : 0)

                    Kit.Words {
                        width: parent.width
                        ui: root.ui
                        size: 16
                        strong: true
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        text: root.s?.name ?? root.p?.name ?? ""
                    }

                    Kit.Words {
                        width: parent.width
                        ui: root.ui
                        color: root.ui.dim
                        elide: Text.ElideMiddle
                        text: root.s?.unit ?? (root.p ? root.p.protocol.toUpperCase() : "")
                    }
                }

                PushButton {
                    id: closer

                    visible: root.closable
                    anchors.right: parent.right
                    anchors.rightMargin: -8
                    y: -4
                    ui: root.ui
                    flat: true
                    bare: true
                    glyph: "dismiss"
                    text: root.model.tr("Close details")
                    onClicked: root.closed()
                }
            }

            Kit.Words {
                visible: text !== ""
                width: parent.width
                ui: root.ui
                size: 14
                color: root.ui.dim
                wrapMode: Text.Wrap
                maximumLineCount: 6
                text: root.s ? root.s.about : root.p ? root.model.reachAbout(root.p) : ""
            }

            // --- Trouble in words ---
            Rectangle {
                visible: root.s !== null && root.model.inTrouble(root.s)
                width: parent.width
                height: trouble.height + 24
                radius: 4
                color: root.s?.state === "looping" ? root.ui.warnBack : root.ui.badBack
                border.color: root.ui.cardStroke

                Glyph {
                    x: 12
                    y: 13
                    ui: root.ui
                    name: root.s?.state === "looping" ? "warning" : "failed"
                    color: root.s?.state === "looping" ? root.ui.warn : root.ui.bad
                }

                Column {
                    id: trouble

                    x: 40
                    y: 12
                    width: parent.width - 52
                    spacing: 8

                    Kit.Words {
                        width: parent.width
                        ui: root.ui
                        wrapMode: Text.Wrap
                        text: root.model.troubleText(root.s)
                    }

                    Kit.Words {
                        id: forget

                        visible: root.s?.state === "failed"
                        ui: root.ui
                        color: root.ui.accentColor
                        text: root.model.tr("Clear the failure")
                        font.underline: forgetMouse.containsMouse || activeFocus
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: text
                        Accessible.onPressAction: root.model.act(root.s.id, "clear")
                        Keys.onReturnPressed: root.model.act(root.s.id, "clear")

                        MouseArea {
                            id: forgetMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.model.act(root.s.id, "clear")
                        }
                    }
                }
            }

            // --- Buttons ---
            Flow {
                width: parent.width
                topPadding: 6
                bottomPadding: 6
                spacing: 8

                Repeater {
                    model: ScriptModel {
                        values: root.model.buttons(root.ui.chosen).filter(what => !["clear", "boot", "pin", "folder"].includes(what))
                    }

                    PushButton {
                        required property string modelData
                        readonly property var deed: root.model.deed(root.ui.chosen, modelData)

                        ui: root.ui
                        enabled: !deed.off
                        accent: ["start", "web"].includes(modelData)
                        text: deed.says
                        onClicked: deed.run()
                    }
                }
            }

            // --- Start by itself ---
            Rectangle {
                visible: root.s !== null
                width: parent.width
                height: 60
                radius: 4
                color: root.ui.card
                border.color: root.ui.cardStroke

                Column {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - (root.s?.boot === "fixed" ? 24 : 76)

                    Kit.Words {
                        width: parent.width
                        ui: root.ui
                        size: 14
                        text: root.model.tr("Start by itself")
                    }

                    Kit.Words {
                        width: parent.width
                        ui: root.ui
                        color: root.ui.dim
                        text: root.s ? root.model.bootText(root.s) : ""
                    }
                }

                Kit.Switcher {
                    id: boot

                    readonly property string next: root.s?.boot === "on" ? "disable" : "enable"

                    visible: root.s !== null && root.s.boot !== "fixed"
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    on: root.s?.boot === "on"
                    opacity: root.model.busy[root.s?.id ?? ""] ? 0.5 : 1
                    activeFocusOnTab: true
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: root.model.tr("Start by itself")
                    Accessible.checkable: true
                    Accessible.checked: on
                    Accessible.onToggleAction: toggled()
                    Keys.onSpacePressed: toggled()
                    onToggled: root.model.act(root.s.id, next)

                    Rectangle {
                        visible: boot.activeFocus
                        anchors.fill: parent
                        anchors.margins: -3
                        radius: 13
                        color: "transparent"
                        border.width: 2
                        border.color: root.ui.text
                    }
                }
            }

            // --- Facts ---
            Section {
                text: root.model.tr("Details")
            }

            Repeater {
                model: root.facts.length

                Fact {
                    required property int index

                    label: root.facts[index]?.[0] ?? ""
                    value: root.facts[index]?.[1] ?? ""
                    ink: label !== root.model.tr("Status") ? root.ui.text : root.s?.state === "failed" ? root.ui.bad : root.s?.state === "looping" ? root.ui.warn : root.ui.text
                }
            }

            // --- Its ports ---
            Section {
                visible: (root.s?.ports.length ?? 0) > 0
                text: root.model.tr("Open ports")
            }

            Repeater {
                model: ScriptModel {
                    values: root.s?.ports ?? []
                }

                CardButton {
                    id: door

                    required property string modelData
                    readonly property var port: root.model.portById[modelData] ?? null

                    width: column.width
                    height: 44
                    ui: root.ui
                    says: port ? `${port.port} ${port.name}, ${root.model.reachText(port)}` : ""
                    onClicked: root.model.goToPort(modelData)

                    Kit.Words {
                        x: 12
                        width: 48
                        anchors.verticalCenter: parent.verticalCenter
                        ui: root.ui
                        strong: true
                        size: 14
                        text: door.port?.port ?? ""
                    }

                    Column {
                        x: 66
                        width: parent.width - x - 34
                        anchors.verticalCenter: parent.verticalCenter

                        Kit.Words {
                            width: parent.width
                            ui: root.ui
                            text: door.port?.name ?? ""
                        }

                        Kit.Words {
                            width: parent.width
                            ui: root.ui
                            color: root.ui.dim
                            text: door.port ? `${door.port.protocol.toUpperCase()}, ${root.model.reachText(door.port)}` : ""
                        }
                    }

                    Glyph {
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        ui: root.ui
                        size: 11
                        name: "chevron-right"
                        color: root.ui.dim
                    }
                }
            }
        }
    }
}
