// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

WidgetCardFrame {
    id: actCard

    required property var bus
    property string screenName: ""

    readonly property bool mediaPlaying: Boolean(actCard.services?.media?.playing)
    readonly property string mediaTitle: String(actCard.services?.media?.title ?? "")
    readonly property string mediaArtist: String(actCard.services?.media?.artist ?? "")
    readonly property real audioVol: Math.max(0, Math.min(1, Number(actCard.services?.audio?.volume ?? 0)))
    readonly property bool audioMuted: Boolean(actCard.services?.audio?.muted)
    readonly property int notifCount: Number(actCard.services?.notifications?.count ?? 0)
    readonly property var recentNotifs: {
        const raw = actCard.services?.notifications?.list;
        return Array.isArray(raw) ? raw.slice(0, 3) : [];
    }

    title: actCard.tr("Media & Activity")
    appIconName: "multimedia-audio-player"
    iconName: "music-note-2"
    iconFilled: false

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: mediaCol.implicitHeight + 16
        radius: Looks.radius.medium
        color: Looks.colors.bg0Base

        ColumnLayout {
            id: mediaCol

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 8
            }
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    WText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: actCard.mediaTitle !== "" ? actCard.mediaTitle : actCard.tr("No media playing")
                        font.weight: Looks.font.weight.strong
                        font.pixelSize: Looks.font.pixelSize.normal
                    }

                    WText {
                        visible: actCard.mediaArtist !== ""
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: actCard.mediaArtist
                        color: Looks.colors.subfg
                        font.pixelSize: Looks.font.pixelSize.normal
                    }
                }

                WPanelIconButton {
                    implicitWidth: 30
                    implicitHeight: 30
                    horizontalPadding: 0
                    verticalPadding: 0
                    onClicked: {
                        if (actCard.services?.media?.previous)
                            actCard.services.media.previous();
                    }

                    contentItem: Item {
                        FluentIcon {
                            anchors.centerIn: parent
                            icon: "previous"
                            filled: true
                            implicitSize: 14
                        }
                    }
                }

                WPanelIconButton {
                    implicitWidth: 32
                    implicitHeight: 32
                    horizontalPadding: 0
                    verticalPadding: 0
                    onClicked: {
                        if (actCard.services?.media?.playPause)
                            actCard.services.media.playPause();
                    }

                    contentItem: Item {
                        FluentIcon {
                            anchors.centerIn: parent
                            icon: actCard.mediaPlaying ? "pause" : "play"
                            filled: true
                            implicitSize: 15
                        }
                    }
                }

                WPanelIconButton {
                    implicitWidth: 30
                    implicitHeight: 30
                    horizontalPadding: 0
                    verticalPadding: 0
                    onClicked: {
                        if (actCard.services?.media?.next)
                            actCard.services.media.next();
                    }

                    contentItem: Item {
                        FluentIcon {
                            anchors.centerIn: parent
                            icon: "next"
                            filled: true
                            implicitSize: 14
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                WPanelIconButton {
                    implicitWidth: 30
                    implicitHeight: 30
                    horizontalPadding: 0
                    verticalPadding: 0
                    iconName: (actCard.audioMuted || actCard.audioVol <= 0.001) ? "speaker-mute" : "speaker"
                    iconSize: 16
                    onClicked: {
                        if (actCard.services?.audio?.toggleMute)
                            actCard.services.audio.toggleMute();
                    }
                }

                WSlider {
                    id: volSlider

                    Layout.fillWidth: true
                    from: 0
                    to: 1
                    value: actCard.audioVol
                    onMoved: {
                        if (actCard.services?.audio?.setVolume)
                            actCard.services.audio.setVolume(volSlider.value);
                    }
                }

                WText {
                    Layout.preferredWidth: 34
                    horizontalAlignment: Text.AlignRight
                    text: `${Math.round(actCard.audioVol * 100)}%`
                    color: Looks.colors.subfg
                    font.pixelSize: Looks.font.pixelSize.normal
                }
            }
        }
    }

    WPanelSeparator {
        visible: !actCard.compactCard
    }

    RowLayout {
        visible: !actCard.compactCard
        Layout.fillWidth: true
        spacing: 8

        FluentIcon {
            icon: "alert"
            implicitSize: 14
            color: Looks.colors.subfg
        }

        WText {
            Layout.fillWidth: true
            text: actCard.notifCount > 0
                ? `${actCard.tr("Notifications")} (${actCard.notifCount})`
                : actCard.tr("Notifications")
            font.weight: Looks.font.weight.strong
            font.pixelSize: Looks.font.pixelSize.normal
        }

        WBorderlessButton {
            implicitHeight: 24
            implicitWidth: openRow.implicitWidth + 10
            onClicked: {
                if (actCard.bus)
                    actCard.bus.open("notifications", actCard.screenName);
            }

            contentItem: Row {
                id: openRow

                anchors.centerIn: parent
                spacing: 4

                WText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: actCard.tr("Open")
                    color: Looks.colors.accentText
                    font.pixelSize: Looks.font.pixelSize.normal
                }

                FluentIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "open"
                    implicitSize: 12
                    color: Looks.colors.accentText
                }
            }
        }
    }

    WText {
        visible: !actCard.compactCard && actCard.recentNotifs.length === 0
        Layout.fillWidth: true
        text: actCard.tr("No recent notifications")
        color: Looks.colors.subfg
        font.pixelSize: Looks.font.pixelSize.normal
    }

    Repeater {
        model: actCard.compactCard ? 0 : actCard.recentNotifs.length

        delegate: Rectangle {
            id: notifRow

            required property int index

            readonly property var entry: actCard.recentNotifs[notifRow.index] ?? ({})
            readonly property string rawAppName: String(notifRow.entry?.appName ?? "")
            readonly property string rawAppIcon: String(notifRow.entry?.appIcon ?? "")
            readonly property var appIdentity: {
                const _rev = actCard.services?.apps?.identityRevision ?? 0;
                const appsSvc = actCard.services?.apps;
                if (!appsSvc || typeof appsSvc.identity !== "function")
                    return null;
                void _rev;
                const candidates = [notifRow.rawAppIcon, notifRow.rawAppName];
                for (let i = 0; i < candidates.length; i++) {
                    const c = candidates[i].trim();
                    if (c === "")
                        continue;
                    const ident = appsSvc.identity(c);
                    if (ident && ident.overridden)
                        return ident;
                }
                const roles = appsSvc.identityRoles ?? ({});
                const roleKeys = Object.keys(roles);
                for (let i = 0; i < candidates.length; i++) {
                    const lc = candidates[i].trim().toLowerCase();
                    if (lc === "")
                        continue;
                    for (let j = 0; j < roleKeys.length; j++) {
                        const rk = roleKeys[j];
                        const spec = roles[rk];
                        if (!spec || spec.preserveOriginal)
                            continue;
                        if ((spec.name && String(spec.name).trim().toLowerCase() === lc)
                            || (spec.icon && String(spec.icon).trim().toLowerCase() === lc)) {
                            const primary = Array.isArray(spec.desktopIds) && spec.desktopIds.length > 0
                                ? String(spec.desktopIds[0])
                                : rk;
                            const ident = appsSvc.identity(primary);
                            if (ident && ident.overridden)
                                return ident;
                        }
                    }
                }
                return null;
            }
            readonly property string iconKey: String(
                notifRow.appIdentity?.iconPath
                || notifRow.appIdentity?.icon
                || notifRow.rawAppIcon
                || notifRow.rawAppName
            )
            readonly property string displayAppName: String(
                notifRow.appIdentity?.name || notifRow.rawAppName
            )

            Layout.fillWidth: true
            implicitHeight: 50
            radius: Looks.radius.medium
            color: notifMouse.containsMouse ? Looks.colors.bg1Hover : Looks.colors.bg0Base

            MouseArea {
                id: notifMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: {
                    if (actCard.bus)
                        actCard.bus.open("notifications", actCard.screenName);
                }
            }

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: 10
                    rightMargin: 10
                    topMargin: 6
                    bottomMargin: 6
                }
                spacing: 10

                WAppIcon {
                    Layout.alignment: Qt.AlignVCenter
                    iconName: notifRow.iconKey
                    services: actCard.services
                    implicitSize: 20
                    tryCustomIcon: false
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        WText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: String(notifRow.entry?.summary || notifRow.displayAppName || "")
                            font.weight: Looks.font.weight.strong
                            font.pixelSize: Looks.font.pixelSize.normal
                        }

                        WText {
                            visible: String(notifRow.entry?.timeStr ?? "") !== ""
                            text: String(notifRow.entry?.timeStr ?? "")
                            color: Looks.colors.subfg
                            font.pixelSize: Looks.font.pixelSize.normal
                        }
                    }

                    WText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: String(notifRow.entry?.body ?? "").replace(/\n+/g, " ")
                        color: Looks.colors.subfg
                        font.pixelSize: Looks.font.pixelSize.normal
                    }
                }
            }
        }
    }
}
