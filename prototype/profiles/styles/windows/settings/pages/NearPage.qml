// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

// Mobile devices and Nearby sharing of Windows on one page: phones, and who may send to this computer
Page {
    id: root

    readonly property var near: root.services?.near ?? null
    readonly property bool shut: Boolean(root.near?.shut)

    Component.onCompleted: root.near?.hold(true)
    Component.onDestruction: root.near?.hold(false)

    ErrorLabel {
        page: root
        width: root.width
        text: root.shut ? root.tr("Closed in the mode Strict of Security.") : root.near?.error ?? ""
    }

    Heading {
        page: root
        text: root.tr("Phone Link")
    }
    SwitchRow {
        page: root
        enabled: Boolean(root.near?.phoneInstalled) && !root.shut
        icon: "smartphone"
        title: root.tr("Allow this PC to access your mobile devices")
        sub: root.near?.phoneInstalled ? root.tr("With the free app KDE Connect, in your own network") : root.tr("%1 is not installed.").arg("kdeconnect")
        on: Boolean(root.near?.phoneOn)
        onMoved: v => root.near.setPhone(v)
    }
    SwitchRow {
        page: root
        enabled: Boolean(root.near?.phoneInstalled) && !root.shut
        icon: "smartphone"
        title: root.tr("Show mobile device in Start")
        sub: root.tr("Its notifications, photos and files beside the menu")
        on: Boolean(root.near?.beside)
        onMoved: v => root.near.setBeside(v)
    }
    ButtonRow {
        page: root
        visible: Boolean(root.near?.phoneOn && root.near.walled)
        icon: "smartphone"
        title: root.tr("The firewall of this computer keeps phones out.")
        button: root.tr("Let phones in")
        onPressed: root.near.openWall()
    }
    Repeater {
        model: KeyedRows {
            objectProp: "id"
            rows: root.near?.phoneOn ? root.near.others : []
        }

        ButtonRow {
            id: other

            required property var modelData

            page: root
            icon: other.modelData.type === "tablet" ? "tablet" : "smartphone"
            title: other.modelData.name
            sub: root.near.lineOf(other.modelData)
            button: other.modelData.asks ? root.tr("Accept") : other.modelData.waits ? root.tr("Cancel") : root.tr("Connect")
            onPressed: {
                if (other.modelData.asks || other.modelData.waits)
                    root.near.answerPair(other.modelData.id, other.modelData.asks);
                else
                    root.near.pair(other.modelData.id);
            }
        }
    }
    Repeater {
        model: KeyedRows {
            objectProp: "id"
            rows: root.near?.phoneOn ? root.near.paired : []
        }

        Expander {
            id: phone

            required property var modelData

            page: root
            icon: phone.modelData.type === "tablet" ? "tablet" : "smartphone"
            title: phone.modelData.name
            sub: root.near.lineOf(phone.modelData)

            InnerRow {
                page: root
                enabled: phone.modelData.here
                opacity: enabled ? 1 : 0.4
                title: root.tr("Find my device")
                sub: root.tr("Let it ring")

                PushButton {
                    page: root
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.tr("Ring")
                    onClicked: root.near.ring(phone.modelData.id)
                }
            }
            Repeater {
                model: KeyedRows {
                    objectProp: "key"
                    rows: root.near.permissions.filter(p => phone.modelData.allowed[p.key] !== undefined)
                }

                InnerSwitch {
                    id: may

                    required property var modelData

                    page: root
                    title: may.modelData.title
                    sub: may.modelData.sub
                    on: Boolean(phone.modelData.allowed[may.modelData.key])
                    onMoved: v => root.near.allow(phone.modelData.id, may.modelData.key, v)
                }
            }
            InnerRow {
                page: root
                title: root.tr("Disconnect this phone")

                PushButton {
                    page: root
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.tr("Remove")
                    onClicked: root.near.unpair(phone.modelData.id)
                }
            }
        }
    }
    ButtonRow {
        page: root
        visible: Boolean(root.near?.phoneOn)
        icon: root.near?.paired.length > 0 ? "open" : "qr_code"
        title: root.tr("Phone Link")
        sub: root.near?.paired.length > 0 ? root.tr("Notifications, files, music") : root.tr("Connect a phone with a code for its camera")
        button: root.near?.paired.length > 0 ? root.tr("Open") : root.tr("Add device")
        onPressed: root.near.open("phone")
    }

    Heading {
        page: root
        text: root.tr("Nearby sharing")
    }
    ComboRow {
        page: root
        enabled: !root.shut
        icon: "near"
        title: root.tr("Nearby sharing")
        sub: root.near?.allUntil > 0 ? root.tr("All until %1").arg(root.services.clock.time(new Date(root.near.allUntil))) : root.tr("Who may send to me, from phones, Windows, Mac and Linux with the free app LocalSend. You are asked each time")
        choices: root.near?.visibleChoices ?? []
        value: root.near?.visible
        onPicked: v => root.near.setVisible(v)
    }
    SwitchRow {
        page: root
        icon: "download"
        title: root.tr("Do not ask for known devices")
        sub: root.tr("Not possible yet: Muda cannot be sure who is sending")
        on: false
        enabled: false
    }
    SwitchRow {
        page: root
        icon: "folder_copy"
        title: root.tr("In the menu of files")
        sub: root.tr("“Send to…” by right click in File Explorer")
        on: Boolean(root.near?.menu)
        onMoved: v => root.near.setMenu(v)
    }
    Expander {
        page: root
        visible: (root.near?.known.length ?? 0) > 0
        icon: "computer"
        title: root.tr("Known devices")

        Repeater {
            model: root.near?.known ?? []

            InnerRow {
                id: friend

                required property var modelData

                page: root
                title: friend.modelData.name

                PushButton {
                    page: root
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.tr("Remove")
                    onClicked: root.near.forget(friend.modelData.id)
                }
            }
        }
    }
    ButtonRow {
        page: root
        icon: "send"
        title: root.tr("Send something")
        sub: root.tr("Or right click on a file and choose Share")
        button: root.tr("Send")
        ready: !root.shut
        onPressed: root.near.openSend([])
    }
}
