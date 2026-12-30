// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Entry {
    id: root

    property var model: null
    property string ident: ""
    // Gone for a moment while the list changes
    property var service: null
    readonly property var now: model.serviceById[ident] ?? null
    readonly property bool trouble: service !== null && model.inTrouble(service)
    readonly property string doing: model.busy[ident] ?? ""
    readonly property var symbols: ({ network: "lan", media: "graphic_eq", development: "code", databases: "database", desktop: "desktop_windows", system: "settings", other: "deployed_code" })
    readonly property string picture: service?.icon ? Quickshell.iconPath(service.icon, true) : ""
    readonly property bool roomy: width > 560

    onNowChanged: if (now) service = now
    Component.onCompleted: service = now

    title: service?.name ?? ""
    under: !service ? "" : trouble ? service.state === "looping" ? model.tr("Started again %1 times").arg(service.restarts) : service.since ? model.tr("Stopped working %1 ago").arg(model.since(service.since)) : model.tr("Stopped working") : service.about || service.unit.replace(/\.service$/, "")
    Accessible.name: service ? `${title}, ${model.stateText(service)}. ${under}` : ""

    front: Rectangle {
        anchors.fill: parent
        radius: 20
        color: root.trouble ? root.look.tone("errorContainer", "#93000a", "#ffdad6") : root.service?.state === "stopped" ? root.look.control : root.look.tone("secondaryContainer", "#384956", "#d3e5f5")

        Symbol {
            anchors.centerIn: parent
            visible: root.picture === "" || root.trouble
            fill: 1
            color: root.trouble ? root.look.tone("onErrorContainer", "#ffdad6", "#410002") : root.service?.state === "stopped" ? root.look.dim : root.look.tone("onSecondaryContainer", "#d3e5f5", "#0c1d29")
            text: root.trouble ? root.service.state === "looping" ? "sync_problem" : "priority_high" : root.symbols[root.service?.kind] ?? "deployed_code"
        }

        Image {
            anchors.centerIn: parent
            visible: !root.trouble
            width: 24
            height: 24
            sourceSize: Qt.size(48, 48)
            opacity: root.service?.state === "stopped" ? 0.6 : 1
            source: root.picture
        }
    }

    end: [
        Symbol {
            visible: root.service?.pinned ?? false
            height: 64
            size: 18
            fill: 1
            color: root.look.accentColor
            text: "star"
        },
        Words {
            visible: root.roomy && root.service?.state === "running" && root.doing === ""
            width: 52
            height: 64
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignRight
            look: root.look
            font.features: ({ tnum: 1 })
            color: (root.service?.cpu ?? 0) >= 5 ? root.look.accentColor : root.look.dim
            text: root.service?.cpu >= 0.05 ? root.model.percent(root.service.cpu) : ""
        },
        Words {
            visible: root.roomy && root.service?.state === "running" && root.doing === ""
            width: 64
            height: 64
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignRight
            look: root.look
            font.features: ({ tnum: 1 })
            color: root.look.dim
            text: root.model.size(root.service?.memory ?? 0)
        },
        Rectangle {
            visible: root.service !== null && (root.service.state !== "running" || root.doing in ({ start: 1, stop: 1, restart: 1 }))
            anchors.verticalCenter: parent?.verticalCenter
            width: stateWords.implicitWidth + 24
            height: 28
            radius: 14
            color: root.trouble ? root.look.tone("errorContainer", "#93000a", "#ffdad6") : root.look.control

            Words {
                id: stateWords

                anchors.centerIn: parent
                look: root.look
                font.pixelSize: 12
                strong: true
                color: root.trouble ? root.look.tone("onErrorContainer", "#ffdad6", "#410002") : root.look.dim
                text: root.service ? root.model.stateText(root.service) : ""
            }
        }
    ]

    more: Column {
        id: details

        readonly property var s: root.service
        readonly property bool alive: s.state !== "stopped" && s.state !== "failed"

        leftPadding: 20
        rightPadding: 20
        topPadding: 4
        bottomPadding: 20
        spacing: 16

        Words {
            width: details.width - 40
            visible: details.s.about !== "" && (root.trouble || implicitWidth > width)
            look: root.look
            color: root.look.dim
            wrapMode: Text.Wrap
            text: details.s.about
        }

        Facts {
            width: details.width - 40
            look: root.look
            facts: {
                const s = details.s, m = root.model, list = [];
                if (s.since && s.state !== "stopped" && s.state !== "looping")
                    list.push([s.state === "failed" ? m.tr("Failed") : m.tr("Running for"), s.state === "failed" ? m.tr("%1 ago").arg(m.since(s.since)) : m.since(s.since)]);
                if (details.alive)
                    list.push([m.tr("Processor"), m.percent(s.cpu)], [m.tr("Memory"), m.size(s.memory) || "0 KB"]);
                if (s.restarts)
                    list.push([m.tr("Started again"), s.restarts === 1 ? m.tr("Once") : m.tr("%1 times").arg(s.restarts)]);
                if (s.program)
                    list.push([m.tr("Program"), s.pid ? `${s.program} (${s.pid})` : s.program]);
                list.push([m.tr("Starts"), m.bootText(s)], [m.tr("Belongs to"), s.scope === "user" ? m.tr("You") : m.tr("The whole computer")], [m.tr("Unit"), s.unit]);
                return list;
            }
        }

        Flow {
            width: details.width - 40
            visible: details.s.ports.length > 0
            spacing: 8

            Words {
                height: 32
                rightPadding: 4
                verticalAlignment: Text.AlignVCenter
                look: root.look
                color: root.look.dim
                font.pixelSize: 13
                text: root.model.tr("Open ports")
            }

            Repeater {
                model: details.s.ports

                Press {
                    required property string modelData
                    readonly property var door: root.model.portById[modelData] ?? null

                    implicitHeight: 32
                    look: root.look
                    tonal: true
                    icon: door?.reach === "computer" ? "computer" : door?.reach === "network" ? "home_work" : "public"
                    text: door?.port ?? ""
                    says: door ? `${root.model.tr("Port")} ${door.port}, ${root.model.reachText(door)}` : ""
                    onClicked: root.model.goToPort(modelData)
                }
            }
        }

        Flow {
            width: details.width - 40
            spacing: 8

            Press {
                look: root.look
                enabled: root.doing === ""
                filled: true
                icon: details.alive ? "stop" : "play_arrow"
                text: details.alive ? root.model.tr("Stop") : root.model.tr("Start")
                onClicked: root.model.act(root.ident, details.alive ? "stop" : "start")
            }

            Press {
                visible: details.alive
                look: root.look
                enabled: root.doing === ""
                tonal: true
                icon: "restart_alt"
                text: root.model.tr("Restart")
                onClicked: root.model.act(root.ident, "restart")
            }

            Press {
                look: root.look
                tonal: true
                icon: "article"
                text: root.model.tr("Log")
                onClicked: root.model.openLog(root.ident)
            }

            Press {
                visible: details.s.state === "failed"
                look: root.look
                enabled: root.doing === ""
                tonal: true
                icon: "done"
                text: root.model.tr("Dismiss")
                onClicked: root.model.act(root.ident, "clear")
            }

            Press {
                visible: details.s.boot !== "fixed"
                look: root.look
                enabled: root.doing === ""
                tonal: true
                chosen: details.s.boot === "on"
                icon: chosen ? "check" : "power_settings_new"
                text: root.model.tr("Starts by itself")
                Accessible.checkable: true
                Accessible.checked: chosen
                onClicked: root.model.act(root.ident, chosen ? "disable" : "enable")
            }

            Press {
                look: root.look
                tonal: true
                icon: "star"
                iconFill: details.s.pinned ? 1 : 0
                chosen: details.s.pinned
                says: details.s.pinned ? root.model.tr("Remove from favourites") : root.model.tr("Add to favourites")
                onClicked: root.model.pin(root.ident, !details.s.pinned)
            }

            Press {
                visible: details.s.file !== ""
                look: root.look
                tonal: true
                icon: "folder_open"
                says: root.model.tr("Open the folder of its file")
                onClicked: root.model.openFolder(root.ident)
            }
        }
    }
}
