// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Entry {
    id: root

    property var model: null
    property string ident: ""
    property var door: null             // stays for a moment after the port closed
    readonly property var now: model.portById[ident] ?? null
    readonly property bool wide: door?.reach === "everybody"
    readonly property string symbol: door?.reach === "computer" ? "computer" : door?.reach === "network" ? "home_work" : "public"
    readonly property bool roomy: width > 480

    onNowChanged: if (now) door = now
    Component.onCompleted: door = now

    title: door ? `${door.port}  ${door.name}` : ""
    under: !door ? "" : [door.protocol.toUpperCase(), door.program !== door.name ? door.program : "", model.addressText(door)].filter(x => x).join(" · ")
    Accessible.name: door ? `${model.tr("Port")} ${title}, ${model.reachText(door)}. ${under}` : ""

    front: Rectangle {
        anchors.fill: parent
        radius: 20
        color: root.wide ? root.look.tone("tertiaryContainer", "#4d4162", "#eaddff") : root.look.tone("secondaryContainer", "#384956", "#d3e5f5")

        Symbol {
            anchors.centerIn: parent
            fill: 1
            color: root.wide ? root.look.tone("onTertiaryContainer", "#eaddff", "#201634") : root.look.tone("onSecondaryContainer", "#d3e5f5", "#0c1d29")
            text: root.symbol
        }
    }

    end: [
        Words {
            visible: root.roomy
            height: 64
            verticalAlignment: Text.AlignVCenter
            look: root.look
            color: root.wide ? root.look.text : root.look.dim
            font.pixelSize: 13
            text: root.door ? root.model.reachText(root.door) : ""
        },
        Press {
            visible: root.door?.web ?? false
            anchors.verticalCenter: parent?.verticalCenter
            look: root.look
            tonal: true
            icon: "open_in_new"
            says: root.model.tr("Open in the browser")
            onClicked: root.model.openWeb(root.ident)
        }
    ]

    more: Column {
        id: details

        readonly property var p: root.door
        readonly property var service: root.model.serviceById[p.service] ?? null

        leftPadding: 20
        rightPadding: 20
        topPadding: 4
        bottomPadding: 20
        spacing: 16

        Words {
            width: details.width - 40
            look: root.look
            color: root.look.dim
            wrapMode: Text.Wrap
            text: root.model.reachAbout(details.p)
        }

        Facts {
            width: details.width - 40
            look: root.look
            facts: {
                const p = details.p, m = root.model;
                const list = [[m.tr("Port"), `${p.port} ${p.protocol.toUpperCase()}`], [m.tr("Address"), p.address]];
                if (p.program)
                    list.push([m.tr("Program"), p.pid ? `${p.program} (${p.pid})` : p.program]);
                list.push([m.tr("Service"), details.service?.name ?? m.tr("None")]);
                return list;
            }
        }

        Flow {
            width: details.width - 40
            spacing: 8

            Press {
                visible: details.p.web
                look: root.look
                filled: true
                icon: "open_in_new"
                text: root.model.tr("Open in the browser")
                onClicked: root.model.openWeb(root.ident)
            }

            Press {
                look: root.look
                tonal: true
                icon: "content_copy"
                text: root.model.tr("Copy address")
                onClicked: root.model.copyAddress(root.ident)
            }

            Press {
                visible: details.service !== null
                look: root.look
                tonal: true
                icon: "arrow_forward"
                text: root.model.tr("Go to its service")
                onClicked: root.model.goToService(details.p.service)
            }

            Press {
                visible: details.p.mine
                look: root.look
                enabled: !root.model.busy[root.ident]
                tonal: true
                ink: root.look.bad
                icon: "close"
                text: root.model.tr("End program")
                onClicked: root.model.end(root.ident)
            }
        }
    }
}
