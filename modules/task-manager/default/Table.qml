// SPDX-License-Identifier: GPL-3.0-or-later
// From: ../nothing/Table.qml (what it does) and ../../services/default (the pieces, look of Caelestia)
// Startup apps and services
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "parts"

Item {
    id: root

    property var ui: null
    readonly property var look: ui?.look ?? null
    readonly property var monitor: ui?.monitor ?? null
    readonly property bool startup: monitor?.page === "startup"
    readonly property string selected: (startup ? monitor?.selectedStartup : monitor?.selectedService) ?? ""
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

    function choose(key: string): void {
        if (root.startup)
            root.monitor.selectedStartup = key;
        else
            root.monitor.selectedService = key;
    }

    function move(by: int): void {
        const at = Math.max(0, Math.min(root.rows.length - 1, root.rows.findIndex(r => r.key === root.selected) + by));
        if (!root.rows[at])
            return;
        root.choose(root.rows[at].key);
        list.positionViewAtIndex(at, ListView.Contain);
    }

    ListView {
        id: list

        x: 16
        y: 12
        width: parent.width - 24
        height: parent.height - 24
        clip: true
        spacing: 2
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        model: root.rows.length
        ScrollBar.vertical: Scroller {
            look: root.look
        }

        delegate: Rectangle {
            id: row

            required property int index
            readonly property var item: root.rows[index] ?? ({ key: "", name: "", about: "", icon: "", state: "", on: false, alarm: false })
            readonly property bool current: item.key === root.selected
            readonly property color ink: current ? root.look.tone("onSecondaryContainer", "#d3e5f5", "#0c1d29") : root.look.text

            width: list.width - 16
            height: 60
            topLeftRadius: current ? 30 : index === 0 ? 24 : 4
            topRightRadius: topLeftRadius
            bottomLeftRadius: current ? 30 : index === root.rows.length - 1 ? 24 : 4
            bottomRightRadius: bottomLeftRadius
            color: Qt.tint(current ? root.look.tone("secondaryContainer", "#384956", "#d3e5f5") : root.look.tone("surfaceContainer", "#1c2024", "#ecedf6"), Qt.alpha(ink, mouse.containsMouse && !current ? 0.08 : 0))

            Image {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                sourceSize: Qt.size(56, 56)
                mipmap: true
                asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                source: row.item.icon
            }

            Symbol {
                visible: !row.item.icon
                x: 20
                anchors.verticalCenter: parent.verticalCenter
                size: 24
                color: row.item.alarm ? root.look.bad : row.current ? row.ink : root.look.dim
                text: row.item.alarm ? "error" : root.startup ? "rocket_launch" : "build"
            }

            Column {
                x: 62
                width: word.x - x - 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Words {
                    width: parent.width
                    look: root.look
                    strong: true
                    color: row.ink
                    text: row.item.name
                }

                Words {
                    width: parent.width
                    visible: text !== ""
                    look: root.look
                    font.pixelSize: 13
                    color: row.current ? row.ink : root.look.dim
                    text: row.item.about
                }
            }

            Words {
                id: word

                anchors.right: parent.right
                anchors.rightMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                look: root.look
                font.pixelSize: 13
                strong: row.item.on || row.item.alarm
                color: row.item.alarm ? root.look.bad : row.current ? row.ink : row.item.on ? root.look.accentColor : root.look.dim
                text: row.item.state
            }

            MouseArea {
                id: mouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.ui.takeKeys();
                    root.choose(row.item.key);
                }
            }
        }
    }

    Words {
        anchors.centerIn: parent
        visible: root.rows.length === 0
        look: root.look
        color: root.look?.dim ?? "white"
        text: root.startup ? root.monitor?.tr("There are no startup apps to show.") ?? "" : root.monitor?.tr("There are no services to show.") ?? ""
    }
}
