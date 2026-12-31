// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.look

// What is sent at the top, the devices around in the middle, what is on its way below
Item {
    id: root

    required property var near
    readonly property bool full: root.near.files.length > 0 || root.near.text !== ""
    readonly property var phones: root.near.paired.filter(d => d.here && d.allowed.share)
    readonly property bool alone: root.near.around.length === 0 && root.phones.length === 0 && root.near.bluetooth.length === 0

    function addText(): void {
        root.near.files = [];
        root.near.text = words.text;
    }

    DropArea {
        anchors.fill: parent
        onDropped: drop => {
            if (drop.hasUrls)
                root.near.files = [...root.near.files, ...drop.urls.map(u => decodeURIComponent(String(u).replace(/^file:\/\//, "")))];
        }
    }

    Column {
        id: top

        x: 24
        y: 22
        width: parent.width - 48
        spacing: 12

        Title {
            width: parent.width
            text: Tr.tr("Send nearby")
        }

        LookRow {
            visible: root.near.files.length > 0
            width: parent.width
            icon: root.near.files.length > 1 ? "folder_copy" : "draft"
            title: root.near.files.length === 1 ? root.near.files[0].split("/").pop() : Tr.tr("%1 files").arg(root.near.files.length)
            sub: root.near.files.length > 1 ? root.near.files.map(f => f.split("/").pop()).join(", ") : ""
            marks: false

            LookButton {
                plain: true
                icon: "close"
                onClicked: root.near.files = []
            }
        }

        Row {
            visible: root.near.files.length === 0
            width: parent.width
            spacing: 8

            LookField {
                id: words

                width: parent.width - pick.width - 8
                hint: Tr.tr("Write a text, or drop files here")
                onTextChanged: root.addText()
            }
            LookButton {
                id: pick

                anchors.verticalCenter: parent.verticalCenter
                text: Tr.tr("Choose a file")
                onClicked: root.near.pickFiles()
            }
        }

        LookText {
            visible: text !== ""
            width: parent.width
            color: Look.bad
            text: root.near.shut ? Tr.tr("Closed in the mode Strict of Security.") : root.near.error
        }
    }

    // The search, while nobody was found
    Column {
        visible: root.alone && !root.near.shut
        anchors.horizontalCenter: parent.horizontalCenter
        y: 230
        width: 380
        spacing: 14

        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 96
            height: 96

            Repeater {
                model: 3

                Rectangle {
                    id: ring

                    required property int index

                    anchors.centerIn: parent
                    width: 32 + ring.index * 32
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: Look.nothing ? 2 : 1.5
                    border.color: Look.nothing ? Look.fg : Look.accent

                    SequentialAnimation on opacity {
                        running: root.alone && !root.near.shut
                        loops: Animation.Infinite

                        PauseAnimation {
                            duration: ring.index * 200
                        }
                        NumberAnimation {
                            from: 0.7
                            to: 0.1
                            duration: 900
                        }
                        PauseAnimation {
                            duration: (2 - ring.index) * 200
                        }
                    }
                }
            }
        }
        LookText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: Tr.tr("Looking for devices…")
        }
        LookText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            soft: true
            font.pixelSize: 12
            text: Tr.tr("On the other device open LocalSend (free, for every phone and computer), or make it visible in Muda. Both in the same network.")
        }
    }

    Flickable {
        id: list

        x: 24
        anchors.top: top.bottom
        anchors.topMargin: 18
        anchors.bottom: bottom.top
        anchors.bottomMargin: 12
        width: parent.width - 48
        contentHeight: found.height
        clip: true
        visible: !root.alone

        Flow {
            id: found

            width: parent.width
            spacing: 12

            component Device: Rectangle {
                id: tile

                property string name: ""
                property string sub: ""
                property string icon: ""

                signal chosen

                width: (found.width - 24) / 3
                height: 148
                radius: Look.radius
                enabled: root.full
                activeFocusOnTab: true
                opacity: enabled ? 1 : 0.55
                color: area.containsMouse ? Look.cardHover : Look.card
                border.width: activeFocus ? 2 : 1
                border.color: activeFocus ? Look.fg : Look.line
                Keys.onReturnPressed: tile.chosen()
                Keys.onSpacePressed: tile.chosen()

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 20
                    width: 56
                    height: 56
                    radius: 28
                    color: Look.nothing ? "transparent" : Qt.alpha(Look.accent, 0.18)
                    border.width: Look.nothing ? 1 : 0
                    border.color: Look.fieldLine

                    LookIcon {
                        anchors.centerIn: parent
                        size: 26
                        name: tile.icon
                    }
                }
                LookText {
                    x: 8
                    y: 88
                    width: parent.width - 16
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    text: tile.name
                }
                LookText {
                    x: 8
                    y: 110
                    width: parent.width - 16
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    soft: true
                    font.pixelSize: 12
                    text: tile.sub
                }
                MouseArea {
                    id: area

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: tile.chosen()
                }
            }

            Repeater {
                model: root.phones

                Device {
                    required property var modelData

                    name: modelData.name
                    sub: ({ smartphone: Tr.tr("Your phone"), tablet: Tr.tr("Your tablet"), tv: Tr.tr("Your TV") })[icon] ?? Tr.tr("Your computer")
                    icon: root.near.iconOf(modelData.type)
                    enabled: root.near.files.length > 0
                    onChosen: {
                        root.near.share(modelData.id, root.near.files);
                        root.near.put({ id: `ph-${Date.now()}`, name: modelData.name, way: "out", state: "done", files: root.near.files.length });
                    }
                }
            }
            Repeater {
                model: root.near.around

                Device {
                    required property var modelData

                    name: modelData.name
                    sub: modelData.known ? Tr.tr("Known") : modelData.model
                    icon: root.near.iconOf(modelData.type)
                    onChosen: root.near.send(modelData.id)
                }
            }
            Repeater {
                model: root.near.bluetooth

                Device {
                    required property var modelData

                    name: modelData.name
                    sub: Tr.tr("Bluetooth, slower")
                    icon: "bluetooth"
                    enabled: root.near.files.length > 0
                    onChosen: root.near.sendBluetooth(modelData)
                }
            }
        }
    }

    Column {
        id: bottom

        x: 24
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 20
        width: parent.width - 48
        spacing: 8

        Repeater {
            model: root.near.jobs.slice(0, 3)

            Rectangle {
                id: job

                required property var modelData
                readonly property bool moves: job.modelData.state === "moving" || job.modelData.state === "waiting"

                width: bottom.width
                height: 56
                radius: Look.small
                color: Look.card
                border.width: 1
                border.color: Look.line

                LookIcon {
                    x: 16
                    anchors.verticalCenter: parent.verticalCenter
                    name: job.modelData.state === "done" ? "check" : job.modelData.state === "error" ? "error" : job.modelData.way === "in" ? "download" : "upload"
                    color: job.modelData.state === "error" ? Look.bad : Look.fg
                }
                LookText {
                    x: 50
                    y: job.moves ? 10 : (parent.height - height) / 2
                    width: parent.width - x - 60
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    text: ({
                            waiting: Tr.tr("%1 has to say yes…"),
                            moving: job.modelData.way === "in" ? Tr.tr("From %1") : Tr.tr("To %1"),
                            done: job.modelData.way === "in" ? Tr.tr("Arrived from %1") : Tr.tr("Sent to %1"),
                            error: `%1: ${job.modelData.word || Tr.tr("Cancelled")}`
                        })[job.modelData.state].replace("%1", job.modelData.name)
                }
                Rectangle {
                    visible: job.moves
                    x: 50
                    y: 37
                    width: parent.width - x - 60
                    height: 4
                    radius: 2
                    color: Look.fieldLine

                    Rectangle {
                        height: parent.height
                        radius: 2
                        width: parent.width * (job.modelData.total > 0 ? Math.min(1, job.modelData.done / job.modelData.total) : 0)
                        color: Look.nothing ? Look.fg : Look.accent
                    }
                }
                LookButton {
                    visible: job.moves
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    plain: true
                    icon: "close"
                    onClicked: root.near.cancel(job.modelData.id)
                }
            }
        }

        LookText {
            width: parent.width
            soft: true
            font.pixelSize: 12
            text: `${Tr.tr("This computer is called %1.").arg(root.near.name)} ${root.near.visible === "all" ? Tr.tr("All may ask to send to it now.") : root.near.visible === "known" ? Tr.tr("Only known devices may send to it.") : Tr.tr("Nobody may send to it now.")}`
        }
    }
}
