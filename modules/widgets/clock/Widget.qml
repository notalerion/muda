// SPDX-License-Identifier: GPL-3.0-or-later
// The differences come from the zones of the system (widgets.py zones), so summer time is right
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property date now: clock.date
    property var zones: []
    readonly property string cities: root.w.settings.cities ?? ""

    function read(): void {
        if (root.w.live)
            root.w.ask(["zones", root.cities], 3600, said => root.zones = said.zones ?? []);
    }

    // The time there, as if it were ours
    function there(offset: int): date {
        return new Date(root.now.getTime() + (offset + root.now.getTimezoneOffset()) * 60000);
    }

    function dayText(offset: int): string {
        const d = root.there(offset), days = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - new Date(root.now.getFullYear(), root.now.getMonth(), root.now.getDate())) / 86400000);
        const hours = (offset + root.now.getTimezoneOffset()) / 60;
        return `${days > 0 ? root.w.tr("Tomorrow") : days < 0 ? root.w.tr("Yesterday") : root.w.tr("Today")}, ${hours > 0 ? "+" : ""}${hours} h`;
    }

    onCitiesChanged: root.read()
    Component.onCompleted: root.read()

    Connections {
        target: root.w

        function onLiveChanged(): void {
            root.read();
        }
    }

    Now {
        id: clock

        live: root.w.live
        seconds: Boolean(root.w.settings.seconds)
    }

    Num {
        id: big

        anchors.horizontalCenter: parent.horizontalCenter
        y: root.w.small ? 2 : 8
        px: root.w.small ? 44 : 56
        text: root.w.clockText(root.now) + (root.w.settings.seconds ? Qt.formatTime(root.now, ":ss") : "")
    }

    Txt {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: big.bottom
        sub: true
        text: root.w.longDate(root.now)
    }

    Rows {
        visible: !root.w.small
        anchors.fill: parent
        anchors.topMargin: 108
        model: root.zones

        delegate: Tile {
            id: zone

            required property var modelData

            width: ListView.view.width
            height: 40

            Column {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 100

                Txt {
                    width: parent.width
                    strong: true
                    text: zone.modelData.name
                }
                Txt {
                    width: parent.width
                    sub: true
                    font.pixelSize: 11
                    text: zone.modelData.zone ? root.dayText(zone.modelData.offset) : root.w.tr("Not known")
                }
            }

            Num {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                visible: Boolean(zone.modelData.zone)
                px: root.w.twelve ? 16 : 20
                text: visible ? Qt.formatTime(root.there(zone.modelData.offset), root.w.twelve ? "h:mm AP" : "HH:mm") : ""
            }
        }
    }
}
