// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

// The phone at the left, its notifications at the right; without a phone: how to connect one
Item {
    id: root

    required property var near
    property string chosen: ""
    readonly property var phone: root.near.paired.find(d => d.id === root.chosen) ?? root.near.phone ?? root.near.paired[0] ?? null
    readonly property bool here: Boolean(root.phone?.here)
    // The notification that is being answered
    property string answering: ""

    Component.onCompleted: root.near.loadQr()

    // ---- Connect one ----

    Item {
        visible: !root.phone
        anchors.fill: parent

        Qr {
            id: code

            x: 72
            anchors.verticalCenter: parent.verticalCenter
            width: 264
            rows: root.near.qr
        }
        Column {
            x: code.visible ? 400 : 72
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 60
            spacing: 14

            Title {
                width: parent.width
                text: Tr.tr("Connect your phone")
            }
            LookText {
                width: parent.width
                soft: true
                text: Tr.tr("1. Scan the code with the camera and install KDE Connect (Android and iPhone).\n2. Be in the same network and open the app.\n3. Choose this computer there, or the phone here, and compare the key.")
            }
            LookButton {
                visible: !root.near.phoneOn
                enabled: root.near.phoneInstalled && !root.near.shut
                primary: true
                text: Tr.tr("Switch on")
                onClicked: root.near.setPhone(true)
            }
            LookText {
                visible: text !== ""
                width: parent.width
                color: Look.bad
                text: root.near.shut ? Tr.tr("Closed in the mode Strict of Security.") : !root.near.phoneInstalled ? Tr.tr("%1 is not installed.").arg("kdeconnect") : root.near.error
            }
            LookText {
                visible: root.near.walled
                width: parent.width
                text: Tr.tr("The firewall of this computer keeps phones out.")
            }
            LookButton {
                visible: root.near.walled
                primary: true
                text: Tr.tr("Let phones in")
                onClicked: root.near.openWall()
            }
            Repeater {
                model: KeyedRows {
                    objectProp: "id"
                    rows: root.near.others
                }

                Pairing {}
            }
            LookText {
                visible: root.near.phoneOn && !root.near.walled && root.near.others.length === 0
                width: parent.width
                text: Tr.tr("Looking for phones… This computer is called %1.").arg(root.near.phones.name || root.near.name)
            }
        }
    }

    component Pairing: LookRow {
        id: pairing

        required property var modelData

        width: parent?.width ?? 0
        icon: root.near.iconOf(modelData.type)
        title: modelData.name
        sub: root.near.lineOf(modelData)
        marks: false

        LookButton {
            visible: pairing.modelData.asks || pairing.modelData.waits
            text: pairing.modelData.asks ? Tr.tr("Decline") : Tr.tr("Cancel")
            onClicked: root.near.answerPair(pairing.modelData.id, false)
        }
        LookButton {
            visible: !pairing.modelData.waits
            primary: true
            text: pairing.modelData.asks ? Tr.tr("Accept") : Tr.tr("Connect")
            onClicked: pairing.modelData.asks ? root.near.answerPair(pairing.modelData.id, true) : root.near.pair(pairing.modelData.id)
        }
    }

    // ---- The phone ----

    Rectangle {
        id: side

        visible: Boolean(root.phone)
        x: 16
        y: 16
        width: 296
        height: parent.height - 32
        radius: Look.radius
        color: Look.card
        border.width: 1
        border.color: Look.line

        Column {
            x: 20
            y: 24
            width: parent.width - 40
            spacing: 16

            // The phone, drawn: its level fills it from below
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 76
                height: 140
                opacity: root.here ? 1 : 0.4

                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: Look.bg
                    border.width: 2
                    border.color: Look.fg
                }
                Rectangle {
                    readonly property real level: (root.phone?.battery?.level ?? 0) / 100

                    x: 5
                    width: parent.width - 10
                    height: (parent.height - 10) * level
                    y: parent.height - 5 - height
                    radius: 10
                    color: level <= 0.15 && !root.phone?.battery?.charging ? Look.bad : Look.nothing ? Look.fg : Look.accent
                    opacity: 0.85
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 10
                    width: 18
                    height: 5
                    radius: 3
                    color: Look.fg
                }
            }
            Column {
                width: parent.width
                spacing: 2

                Title {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: Look.nothing ? 26 : 20
                    text: root.phone?.name ?? ""
                }
                LookText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    soft: true
                    text: root.phone ? root.near.lineOf(root.phone) : ""
                }
            }
            // Several phones: which one
            Flow {
                visible: root.near.paired.length > 1
                width: parent.width
                spacing: 6

                Repeater {
                    model: KeyedRows {
                        objectProp: "id"
                        rows: root.near.paired
                    }

                    LookButton {
                        required property var modelData

                        primary: modelData.id === root.phone?.id
                        text: modelData.name
                        onClicked: root.chosen = modelData.id
                    }
                }
            }
            Grid {
                anchors.horizontalCenter: parent.horizontalCenter
                columns: 3
                columnSpacing: 12
                rowSpacing: 14
                enabled: root.here

                RoundButton {
                    icon: "upload_file"
                    text: Tr.tr("Send a file")
                    enabled: Boolean(root.phone?.allowed.share)
                    onClicked: root.near.pickShare(root.phone.id)
                }
                RoundButton {
                    icon: "photo_library"
                    text: Tr.tr("Photos and files")
                    enabled: Boolean(root.phone?.allowed.sftp) && !root.near.lacks.includes("sshfs")
                    onClicked: root.near.openFiles(root.phone.id)
                }
                RoundButton {
                    icon: "content_paste"
                    text: Tr.tr("Send clipboard")
                    enabled: Boolean(root.phone?.allowed.clipboard)
                    onClicked: root.near.sendClipboard(root.phone.id)
                }
                RoundButton {
                    icon: "notifications_active"
                    text: Tr.tr("Ring")
                    enabled: Boolean(root.phone?.allowed.findmyphone)
                    onClicked: root.near.ring(root.phone.id)
                }
                RoundButton {
                    icon: "videocam"
                    text: Tr.tr("Webcam")
                    lit: root.near.webcam
                    enabled: !root.near.lacks.includes("scrcpy")
                    onClicked: root.near.setWebcam(!root.near.webcam)
                }
                RoundButton {
                    icon: "settings"
                    text: Tr.tr("Settings")
                    onClicked: SettingsKit.services.session.openSettings("near")
                }
            }
        }

        // Music of the phone
        Rectangle {
            visible: Boolean(root.phone?.media)
            x: 12
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 12
            width: parent.width - 24
            height: 64
            radius: Look.small
            color: Look.field

            Column {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - keys.width - 26

                LookText {
                    width: parent.width
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    text: root.phone?.media?.title ?? ""
                }
                LookText {
                    width: parent.width
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    soft: true
                    font.pixelSize: 12
                    text: root.phone?.media?.artist ?? ""
                }
            }
            Row {
                id: keys

                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: [["previous", "skip_previous"], ["play", "play_arrow"], ["next", "skip_next"]]

                    Rectangle {
                        id: key

                        required property var modelData

                        width: 34
                        height: 34
                        radius: Look.buttonRadius
                        color: keyArea.containsMouse ? Look.cardHover : "transparent"

                        LookIcon {
                            anchors.centerIn: parent
                            name: key.modelData[0] === "play" && root.phone?.media?.playing ? "pause" : key.modelData[1]
                        }
                        MouseArea {
                            id: keyArea

                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.near.media(root.phone.id, key.modelData[0])
                        }
                    }
                }
            }
        }
    }

    Item {
        visible: Boolean(root.phone)
        x: side.x + side.width + 24
        y: 24
        width: parent.width - x - 24
        height: parent.height - 40

        Title {
            id: head

            width: parent.width
            text: Tr.tr("Notifications")
        }
        LookText {
            id: wrong

            anchors.top: head.bottom
            anchors.topMargin: 6
            width: parent.width
            visible: text !== ""
            height: visible ? implicitHeight : 0
            color: Look.bad
            text: root.near.error
        }
        LookText {
            anchors.centerIn: parent
            visible: (root.phone?.notes.length ?? 0) === 0
            soft: true
            text: !root.here ? Tr.tr("The phone is not in this network now") : !root.phone?.allowed.notifications ? Tr.tr("Notifications of this phone are switched off") : Tr.tr("Nothing new on the phone")
        }
        ListView {
            anchors.top: wrong.bottom
            anchors.topMargin: 12
            anchors.bottom: parent.bottom
            width: parent.width
            clip: true
            spacing: 8
            currentIndex: -1
            keyNavigationEnabled: false
            model: KeyedRows {
                objectProp: "id"
                rows: root.phone?.notes ?? []
            }

            delegate: Rectangle {
                id: note

                required property var modelData
                readonly property bool open: root.answering === note.modelData.id

                width: ListView.view.width
                height: words.height + 24
                radius: Look.small
                color: Look.card
                border.width: 1
                border.color: Look.line

                Rectangle {
                    x: 14
                    y: 14
                    width: 36
                    height: 36
                    radius: Look.windows ? 4 : 18
                    color: Look.field

                    Image {
                        id: picture

                        anchors.fill: parent
                        anchors.margins: 4
                        source: note.modelData.icon ? `file://${note.modelData.icon}` : ""
                        sourceSize: Qt.size(56, 56)
                        fillMode: Image.PreserveAspectFit
                    }
                    LookText {
                        anchors.centerIn: parent
                        visible: picture.status !== Image.Ready
                        text: note.modelData.app.slice(0, 1).toUpperCase()
                        font.weight: Font.DemiBold
                    }
                }
                Column {
                    id: words

                    x: 62
                    y: 12
                    width: parent.width - x - 14
                    spacing: 3

                    Heading {
                        width: parent.width - 30
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        soft: true
                        font.pixelSize: 11
                        text: note.modelData.app
                    }
                    LookText {
                        width: parent.width
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        font.weight: Font.DemiBold
                        text: note.modelData.title
                    }
                    LookText {
                        width: parent.width
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        text: note.modelData.text
                    }
                    LookButton {
                        visible: note.modelData.answers && !note.open
                        color: Look.field
                        text: Tr.tr("Answer")
                        onClicked: {
                            root.answering = note.modelData.id;
                            answer.input.forceActiveFocus();
                        }
                    }
                    Row {
                        visible: note.open
                        width: parent.width
                        spacing: 8

                        LookField {
                            id: answer

                            width: parent.width - go.width - 8
                            hint: Tr.tr("Answer")
                            onAccepted: go.clicked()
                        }
                        LookButton {
                            id: go

                            anchors.verticalCenter: parent.verticalCenter
                            primary: true
                            enabled: answer.text.trim() !== ""
                            text: Tr.tr("Send")
                            onClicked: {
                                root.near.reply(root.phone.id, note.modelData.id, answer.text);
                                answer.text = "";
                                root.answering = "";
                            }
                        }
                    }
                }
                LookButton {
                    visible: note.modelData.closes
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    y: 4
                    plain: true
                    icon: "close"
                    onClicked: root.near.dismiss(root.phone.id, note.modelData.id)
                }
            }
        }
    }
}
