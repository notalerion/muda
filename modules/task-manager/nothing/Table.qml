// SPDX-License-Identifier: GPL-3.0-or-later
// Startup apps and services
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell

Item {
    id: root

    property var ui: null
    readonly property var monitor: ui?.monitor ?? null
    readonly property bool startup: monitor?.page === "startup"
    readonly property var rows: {
        if (!monitor)
            return [];
        const wanted = monitor.filter.toLowerCase();
        if (startup)
            return monitor.startup.filter(s => s.name.toLowerCase().includes(wanted)).map(s => ({
                        key: s.id, name: s.name, about: s.comment || s.command, on: s.on, alarm: false, state: s.on ? monitor.tr("Enabled") : monitor.tr("Disabled"),
                        icon: monitor.styled(monitor.pictureOf(s.icon))
                    }));
        return monitor.services.filter(s => `${s.name} ${s.about}`.toLowerCase().includes(wanted)).map(s => ({
                    key: `${s.user ? "user" : "system"}|${s.name}`, name: s.name.replace(/\.service$/, ""), about: s.about, on: s.state === "active", alarm: s.state === "failed", icon: "",
                    state: s.state === "failed" ? monitor.tr("Failed") : s.sub === "running" ? monitor.tr("Running") : s.state === "active" ? monitor.tr("Done") : monitor.tr("Stopped")
                }));
    }

    ListView {
        id: list

        x: 16
        y: 12
        width: parent.width - 24
        height: parent.height - 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        model: root.rows.length
        ScrollBar.vertical: Bar {
            ui: root.ui
        }

        delegate: Rectangle {
            id: row

            required property int index
            readonly property var item: root.rows[index] ?? ({ key: "", name: "", about: "", icon: "", state: "" })
            readonly property bool current: item.key === (root.startup ? root.monitor.selectedStartup : root.monitor.selectedService)
            readonly property int inset: item.icon ? 48 : 16

            width: list.width - 16
            height: 48
            radius: 14
            color: mouse.containsMouse || current ? root.ui.hover : "transparent"
            border.width: current ? 1 : 0
            border.color: root.ui.text

            Image {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 22
                height: 22
                sourceSize: Qt.size(44, 44)
                mipmap: true
                asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                source: row.item.icon
            }

            Words {
                x: row.inset
                y: 7
                width: parent.width - x - 130
                ui: root.ui
                text: row.item.name
            }

            Words {
                x: row.inset
                y: 26
                width: parent.width - x - 130
                ui: root.ui
                size: 11
                color: root.ui.dim
                text: row.item.about
            }

            Words {
                anchors.right: parent.right
                anchors.rightMargin: 34
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                size: 11
                mono: true
                color: row.item.on ? root.ui.text : root.ui.dim
                text: row.item.state
            }

            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                width: 8
                height: 8
                radius: 4
                color: row.item.alarm ? root.ui.red : row.item.on ? root.ui.text : "transparent"
                border.width: row.item.alarm || row.item.on ? 0 : 1
                border.color: root.ui.dim
            }

            MouseArea {
                id: mouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.startup ? root.monitor.selectedStartup = row.item.key : root.monitor.selectedService = row.item.key
            }
        }
    }

    Words {
        anchors.centerIn: parent
        visible: root.rows.length === 0
        ui: root.ui
        color: root.ui?.dim ?? "white"
        text: root.startup ? root.monitor?.tr("There are no startup apps to show.") ?? "" : root.monitor?.tr("There are no services to show.") ?? ""
    }
}
