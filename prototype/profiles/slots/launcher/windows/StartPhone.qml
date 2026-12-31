// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.pieces
import "../../../styles/windows"

// The phone beside the Start menu, as in Windows 11; without a phone: how to connect one
WPane {
    id: root

    required property var services
    // Its python watcher runs only while the card is seen (or phones are on)
    property bool shown: false
    readonly property var near: root.services?.near ?? null
    readonly property var phone: root.near?.phone ?? root.near?.paired[0] ?? null
    readonly property bool here: Boolean(root.phone?.here)
    readonly property var asking: root.near?.others ?? []

    signal leave()

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function openLink(): void {
        root.near.open("phone");
        root.leave();
    }

    property bool held: false
    function syncHold(): void {
        if (root.held === root.shown || !root.near)
            return;
        root.held = root.shown;
        root.near.hold(root.held);
    }

    onShownChanged: root.syncHold()
    Component.onCompleted: root.syncHold()
    Component.onDestruction: {
        if (root.held)
            root.near?.hold(false);
    }

    contentItem: Item {
        implicitWidth: root.width - 2
        implicitHeight: root.height - 2

        BodyRectangle {
            anchors.fill: parent
        }

        // ---- No phone yet ----

        ColumnLayout {
            visible: !root.phone
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                margins: 24
            }
            spacing: 12

            FluentIcon {
                Layout.alignment: Qt.AlignHCenter
                icon: "phone"
                implicitSize: 48
            }
            WText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: root.tr("Use your phone from this PC")
                font.pixelSize: Looks.font.pixelSize.xlarger
                font.weight: Looks.font.weight.strong
            }
            WText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                color: Looks.colors.subfg
                text: !root.near?.phoneInstalled ? root.tr("%1 is not installed.").arg("kdeconnect") : root.near.shut ? root.tr("Closed in the mode Strict of Security.") : root.near.walled ? root.tr("The firewall of this computer keeps phones out.") : root.near.error || root.tr("Notifications, photos, files and clipboard, with the free app KDE Connect")
            }
            Repeater {
                model: KeyedRows {
                    objectProp: "id"
                    rows: root.asking.slice(0, 3)
                }

                WBorderedButton {
                    id: other

                    required property var modelData

                    Layout.fillWidth: true
                    implicitHeight: 52
                    onClicked: other.modelData.asks || other.modelData.waits ? root.near.answerPair(other.modelData.id, other.modelData.asks) : root.near.pair(other.modelData.id)

                    contentItem: Column {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        WText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: `${other.modelData.asks ? root.tr("Accept") : other.modelData.waits ? root.tr("Cancel") : root.tr("Connect")} ${other.modelData.name}`
                        }
                        WText {
                            width: parent.width
                            elide: Text.ElideRight
                            color: Looks.colors.subfg
                            text: root.near.lineOf(other.modelData)
                        }
                    }
                }
            }
            WButton {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 4
                visible: Boolean(root.near?.phoneInstalled) && !root.near.shut
                checked: true
                implicitHeight: 32
                horizontalAlignment: Text.AlignHCenter
                text: root.near?.walled ? root.tr("Let phones in") : root.tr("Connect a phone")
                onClicked: {
                    if (root.near.walled)
                        return root.near.openWall();
                    if (!root.near.phoneOn)
                        root.near.setPhone(true);
                    root.openLink();
                }
            }
        }

        // ---- The phone ----

        ColumnLayout {
            visible: Boolean(root.phone)
            anchors.fill: parent
            anchors.margins: 16
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 8
                spacing: 12

                FluentIcon {
                    icon: "phone"
                    filled: root.here
                    implicitSize: 32
                    color: root.here ? Looks.colors.accent : Looks.colors.subfg
                }
                Column {
                    Layout.fillWidth: true
                    spacing: 2

                    WText {
                        width: parent.width
                        elide: Text.ElideRight
                        text: root.phone?.name ?? ""
                        font.pixelSize: Looks.font.pixelSize.larger
                        font.weight: Looks.font.weight.strong
                    }
                    WText {
                        width: parent.width
                        elide: Text.ElideRight
                        color: Looks.colors.subfg
                        text: root.phone ? root.near.lineOf(root.phone) : ""
                    }
                }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 8
                rowSpacing: 8

                Repeater {
                    model: [
                        { what: "share", icon: "share", text: root.tr("Send a file"), needs: "share" },
                        { what: "files", icon: "image", text: root.tr("Photos"), needs: "sftp" },
                        { what: "clipboard", icon: "clipboard", text: root.tr("Clipboard"), needs: "clipboard" },
                        { what: "ring", icon: "alert", text: root.tr("Ring"), needs: "findmyphone" }
                    ]

                    WBorderedButton {
                        id: act

                        required property var modelData

                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        implicitHeight: 60
                        enabled: root.here && Boolean(root.phone?.allowed[act.modelData.needs]) && !(act.modelData.needs === "sftp" && root.near.lacks.includes("sshfs"))
                        opacity: act.enabled ? 1 : 0.45
                        onClicked: {
                            const id = root.phone.id;
                            switch (act.modelData.what) {
                            case "share":
                                root.near.pickShare(id);
                                return root.leave();
                            case "files":
                                root.near.openFiles(id);
                                return root.leave();
                            case "clipboard":
                                return root.near.sendClipboard(id);
                            case "ring":
                                return root.near.ring(id);
                            }
                        }

                        contentItem: Column {
                            anchors.centerIn: parent
                            spacing: 6

                            FluentIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                icon: act.modelData.icon
                                implicitSize: 20
                            }
                            WText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: act.modelData.text
                            }
                        }
                    }
                }
            }

            WText {
                Layout.fillWidth: true
                visible: text !== ""
                wrapMode: Text.WordWrap
                color: Looks.colors.subfg
                text: root.near?.error ?? ""
            }

            WText {
                text: root.tr("Recent")
                font.pixelSize: Looks.font.pixelSize.large
                font.weight: Looks.font.weight.strong
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                boundsBehavior: Flickable.StopAtBounds
                model: KeyedRows {
                    objectProp: "id"
                    rows: root.phone?.notes ?? []
                }

                WText {
                    anchors.centerIn: parent
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: parent.count === 0
                    color: Looks.colors.subfg
                    text: root.here ? root.tr("No notifications") : root.tr("The phone is not in this network now")
                }

                delegate: WButton {
                    id: note

                    required property var modelData

                    width: ListView.view.width
                    implicitHeight: 54
                    onClicked: root.openLink()

                    contentItem: Column {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        WText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: note.modelData.title || note.modelData.app
                        }
                        WText {
                            width: parent.width
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            color: Looks.colors.subfg
                            text: `${note.modelData.app} · ${note.modelData.text.replace(/\s+/g, " ")}`
                        }
                    }
                }
            }

            WBorderedButton {
                Layout.fillWidth: true
                implicitHeight: 32
                horizontalAlignment: Text.AlignHCenter
                text: root.tr("Open Phone Link")
                onClicked: root.openLink()
            }
        }
    }
}
