// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var board: root.services?.layouts ?? null

    Component.onCompleted: root.board?.load()

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Language")
    }
    ComboRow {
        page: root
        icon: "globe"
        title: root.tr("Windows display language")
        sub: root.tr("Settings and the desktop appear in this language")
        value: root.sys?.language ?? ""
        choices: root.sys?.languages ?? []
        onPicked: v => root.sys.setLanguage(v)
    }
    LinkRow {
        page: root
        visible: Boolean(root.sys?.hasTool("kcm_regionandlang"))
        external: true
        icon: "link"
        title: root.tr("Language and formats of your apps")
        onOpened: root.sys.openTool("kcm_regionandlang")
    }

    Heading {
        page: root
        text: root.tr("Keyboards")
    }
    Repeater {
        model: root.board?.list ?? []

        LinkRow {
            id: layout

            required property var modelData
            required property int index

            page: root
            arrow: false
            icon: "keyboard"
            title: layout.modelData.name
            sub: layout.index === 0 ? root.tr("Used after sign-in") : layout.modelData.language
            onOpened: root.board.use(layout.index)

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                PushButton {
                    page: root
                    visible: layout.index > 0
                    text: root.tr("Use first")
                    onClicked: root.board.first(layout.index)
                }
                PushButton {
                    page: root
                    visible: (root.board?.list.length ?? 0) > 1
                    text: root.tr("Remove")
                    onClicked: root.board.remove(layout.index)
                }
            }
        }
    }
    LinkRow {
        page: root
        arrow: false
        icon: "add"
        enabled: !root.board?.full
        title: root.tr("Add a keyboard")
        sub: root.board?.full ? root.tr("Four is the most that can be used at the same time") : root.tr("Win + Space goes from one to the next")
        onOpened: adding.open()

        PushButton {
            page: root
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            enabled: !root.board?.full
            text: root.tr("Add")
            onClicked: {
                if (enabled)
                    adding.open();
            }
        }
    }
    Label {
        page: root
        visible: Boolean(root.board?.error)
        text: root.board?.error ?? ""
    }

    Dialog {
        id: adding

        property var chosen: null

        page: root
        title: root.tr("Add a keyboard")
        accept: root.tr("Add")
        ready: adding.chosen !== null
        onOpened: {
            adding.chosen = null;
            wanted.text = "";
            wanted.input.forceActiveFocus();
        }
        onAccepted: root.board.add(adding.chosen.layout, adding.chosen.variant)

        SearchBox {
            id: wanted

            page: root
            width: parent.width
            hint: root.tr("Search a language or keyboard")
        }
        ListView {
            id: every

            width: parent.width
            height: 280
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: adding.opened ? (root.board?.all ?? []).filter(l => `${l.name} ${l.layout}`.toLowerCase().includes(wanted.text.trim().toLowerCase())) : []

            delegate: Rectangle {
                id: row

                required property var modelData

                width: every.width
                height: 36
                radius: 4
                color: adding.chosen === row.modelData ? (root.kit?.cardPressed ?? "#18ffffff") : area.containsMouse ? (root.kit?.rowHover ?? "#0fffffff") : "transparent"

                Rectangle {
                    visible: adding.chosen === row.modelData
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: 16
                    radius: 1.5
                    color: root.kit?.accent ?? "#4cc2ff"
                }
                Label {
                    page: root
                    x: 12
                    width: parent.width - 24
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: row.modelData.name
                }
                MouseArea {
                    id: area

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: adding.chosen = row.modelData
                }
            }
        }
    }

    Heading {
        page: root
        text: root.tr("Region")
    }
    Repeater {
        // Each: { key, icon, title, sub, value, choices }
        model: root.sys?.regionKeys ?? []

        ComboRow {
            id: row

            required property string modelData
            readonly property var entry: root.sys.regionEntry(row.modelData)

            page: root
            icon: row.entry.icon
            title: row.entry.title
            sub: row.entry.sub
            value: row.entry.value
            choices: row.entry.choices
            onPicked: v => root.sys.setRegion(row.modelData, v)
        }
    }
}
