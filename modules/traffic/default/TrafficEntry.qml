pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "kit" as Kit
import "parts" as Parts

Parts.Entry {
    id: root

    property var model: null
    property string ident: ""
    property var cached: null
    readonly property bool isApp: ident.startsWith("app:")
    readonly property var live: model.itemOf(ident)
    readonly property bool alert: cached !== null && model.isAlertCategory(cached.category)
    readonly property bool warn: cached !== null && model.isWarnCategory(cached.category)
    readonly property string picture: cached ? model.pictureOf(cached) : ""
    readonly property var appConns: isApp && cached ? model.connectionsOfApp(ident) : []
    readonly property bool roomy: width > 560
    signal jumpConnection(string connId)
    signal jumpApp(string appKey)

    onLiveChanged: if (live) cached = live
    Component.onCompleted: cached = live

    title: !cached ? "" : isApp ? cached.name : cached.destination
    under: !cached ? "" : isApp ? cached.headline : `${cached.appName} · ${cached.remoteIp}:${cached.remotePort} · ${cached.networkType}`
    Accessible.name: cached ? `${title}. ${under}` : ""

    front: Rectangle {
        anchors.fill: parent
        radius: 20
        color: root.alert
            ? root.look.tone("errorContainer", "#93000a", "#ffdad6")
            : root.warn
                ? root.look.tone("tertiaryContainer", "#4b3e1a", "#ffdf9e")
                : root.cached?.active
                    ? root.look.tone("secondaryContainer", "#384956", "#d3e5f5")
                    : root.look.control

        Parts.Symbol {
            anchors.centerIn: parent
            visible: root.picture === "" || root.alert
            fill: 1
            color: root.alert
                ? root.look.tone("onErrorContainer", "#ffdad6", "#410002")
                : root.warn
                    ? root.look.tone("onTertiaryContainer", "#ffdf9e", "#261a00")
                    : root.look.tone("onSecondaryContainer", "#d3e5f5", "#0c1d29")
            text: root.cached?.category === "telemetry" ? "radar"
                : root.cached?.category === "unencrypted" ? "no_encryption"
                : root.warn ? "visibility_off"
                : "public"
        }

        Image {
            anchors.centerIn: parent
            visible: !root.alert && root.picture !== ""
            width: 24
            height: 24
            sourceSize: Qt.size(48, 48)
            mipmap: true
            opacity: root.cached?.active ? 1 : 0.6
            source: root.picture
        }
    }

    end: [
        Parts.Words {
            visible: root.roomy && root.cached !== null
            height: 64
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignRight
            look: root.look
            color: root.cached?.active ? root.look.text : root.look.dim
            font.pixelSize: 13
            text: !root.cached ? "" : root.isApp
                ? (root.cached.activeConnections > 0 ? root.model.tr("%1 active").arg(root.cached.activeConnections) : root.model.tr("%1 recent").arg(root.cached.totalConnections))
                : `${root.cached.proto} · ${root.model.statusText(root.cached)}`
        },
        Rectangle {
            visible: root.cached !== null
            anchors.verticalCenter: parent?.verticalCenter
            width: badgeWords.implicitWidth + 22
            height: 28
            radius: 14
            color: root.alert
                ? root.look.tone("errorContainer", "#93000a", "#ffdad6")
                : root.warn
                    ? root.look.tone("tertiaryContainer", "#4b3e1a", "#ffdf9e")
                    : root.look.control

            Parts.Words {
                id: badgeWords

                anchors.centerIn: parent
                look: root.look
                font.pixelSize: 12
                strong: true
                color: root.alert
                    ? root.look.tone("onErrorContainer", "#ffdad6", "#410002")
                    : root.warn
                        ? root.look.tone("onTertiaryContainer", "#ffdf9e", "#261a00")
                        : root.look.dim
                text: root.cached ? root.model.categoryLabel(root.cached.category) : ""
            }
        }
    ]

    more: Column {
        id: details

        leftPadding: 20
        rightPadding: 20
        topPadding: 4
        bottomPadding: 20
        spacing: 16

        Rectangle {
            width: details.width - 40
            height: explainText.height + 24
            radius: 16
            color: root.alert
                ? root.look.tone("errorContainer", "#93000a", "#ffdad6")
                : root.warn
                    ? root.look.tone("tertiaryContainer", "#4b3e1a", "#ffdf9e")
                    : root.look.control

            Parts.Words {
                id: explainText

                x: 16
                y: 12
                width: parent.width - 32
                look: root.look
                wrapMode: Text.Wrap
                color: root.alert
                    ? root.look.tone("onErrorContainer", "#ffdad6", "#410002")
                    : root.warn
                        ? root.look.tone("onTertiaryContainer", "#ffdf9e", "#261a00")
                        : root.look.text
                text: root.cached?.explanation ?? ""
            }
        }

        Parts.Facts {
            width: details.width - 40
            look: root.look
            facts: root.model.factsOf(root.ident)
        }

        Flow {
            width: details.width - 40
            visible: root.isApp && root.appConns.length > 0
            spacing: 8

            Parts.Words {
                height: 32
                rightPadding: 4
                verticalAlignment: Text.AlignVCenter
                look: root.look
                color: root.look.dim
                font.pixelSize: 13
                text: root.model.tr("Destinations")
            }

            Repeater {
                model: ScriptModel {
                    values: root.appConns.map(c => c.id)
                }

                Parts.Press {
                    required property string modelData
                    readonly property var conn: root.model.connById[modelData] ?? null
                    readonly property bool cAlert: conn !== null && root.model.isAlertCategory(conn.category)

                    implicitHeight: 32
                    look: root.look
                    tonal: true
                    chosen: cAlert
                    icon: conn?.category === "telemetry" ? "radar"
                        : conn?.category === "unencrypted" ? "no_encryption"
                        : conn?.isLocal ? "lan"
                        : conn?.encrypted ? "lock" : "public"
                    text: conn ? `${conn.destination} (${conn.proto})` : ""
                    says: conn ? `${conn.destination}, ${conn.proto}, ${root.model.categoryLabel(conn.category)}` : ""
                    onClicked: root.jumpConnection(modelData)
                }
            }
        }

        Flow {
            width: details.width - 40
            spacing: 8

            Parts.Press {
                implicitHeight: 36
                look: root.look
                filled: true
                icon: "content_copy"
                text: root.model.tr("Copy details")
                onClicked: root.model.copyDetails(root.ident)
            }

            Parts.Press {
                implicitHeight: 36
                look: root.look
                tonal: true
                icon: "link"
                text: root.isApp ? root.model.tr("Copy destinations") : root.model.tr("Copy address")
                onClicked: root.model.copyDestination(root.ident)
            }

            Parts.Press {
                visible: Boolean(root.cached?.exe)
                implicitHeight: 36
                look: root.look
                tonal: true
                icon: "terminal"
                text: root.model.tr("Copy binary path")
                onClicked: root.model.copyPath(root.ident)
            }

            Parts.Press {
                visible: !root.isApp && Boolean(root.cached?.appKey)
                implicitHeight: 36
                look: root.look
                tonal: true
                icon: "apps"
                text: root.cached ? root.model.tr("Inspect %1").arg(root.cached.appName) : ""
                onClicked: root.jumpApp(root.cached.appKey)
            }
        }
    }
}
