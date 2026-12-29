// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph Media & Activity widget card: red circular play/pause focal button,
// interactive dot volume bar, and recent plain-text notifications list.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/nothing"

Rectangle {
    id: actCard

    required property var services
    required property GlyphTheme theme
    required property var bus
    property string screenName: ""

    readonly property bool mediaPlaying: Boolean(actCard.services?.media?.playing)
    readonly property string mediaTitle: String(actCard.services?.media?.title ?? "")
    readonly property string mediaArtist: String(actCard.services?.media?.artist ?? "")
    readonly property real audioVol: Math.max(0, Math.min(1, Number(actCard.services?.audio?.volume ?? 0)))
    readonly property bool audioMuted: Boolean(actCard.services?.audio?.muted)
    readonly property int notifCount: Math.max(0, Number(actCard.services?.notifications?.count ?? 0))
    readonly property var recentNotifs: {
        const raw = actCard.services?.notifications?.list;
        return Array.isArray(raw) ? raw.slice(0, 3) : [];
    }

    function tr(text: string): string {
        return actCard.services?.i18n ? actCard.services.i18n.tr(text) : text;
    }

    function stripMarkup(raw: string): string {
        return String(raw ?? "")
            .replace(/<br\s*\/?>/gi, " ")
            .replace(/<\/?[a-zA-Z][^>]*>/g, "")
            .replace(/\s+/g, " ")
            .trim();
    }

    implicitHeight: actCol.implicitHeight + 32
    radius: 24
    color: actCard.theme.s1
    border {
        width: 1
        color: actCard.theme.s3
    }

    ColumnLayout {
        id: actCol

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 16
        }
        spacing: 12

        GlyphLabel {
            text: actCard.tr("media & activity")
            px: 10
            color: actCard.theme.grey
        }

        // Now Playing + Volume container
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: mediaInner.implicitHeight + 20
            radius: 16
            color: actCard.theme.s2
            border {
                width: 1
                color: actCard.theme.s3
            }

            ColumnLayout {
                id: mediaInner

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 10
                }
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            text: actCard.mediaTitle !== "" ? actCard.mediaTitle : actCard.tr("No media playing")
                            color: actCard.theme.fg
                            font {
                                family: actCard.theme.fonts.ui
                                pixelSize: 13
                                weight: Font.Medium
                            }
                        }

                        GlyphLabel {
                            visible: actCard.mediaArtist !== ""
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: actCard.mediaArtist
                            px: 9
                            color: actCard.theme.grey
                        }
                    }

                    // Previous button
                    Rectangle {
                        implicitWidth: 28
                        implicitHeight: 28
                        radius: 14
                        color: prevMa.containsMouse ? actCard.theme.fg : actCard.theme.s1
                        border {
                            width: 1
                            color: prevMa.containsMouse ? actCard.theme.fg : actCard.theme.s3
                        }

                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "‹"
                            color: prevMa.containsMouse ? actCard.theme.ink : actCard.theme.fg
                            font {
                                family: actCard.theme.fonts.mono
                                pixelSize: 14
                            }
                        }

                        MouseArea {
                            id: prevMa

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (actCard.services?.media?.previous)
                                    actCard.services.media.previous();
                            }
                        }
                    }

                    // Signature Nothing Red circular play/pause focal button
                    Rectangle {
                        implicitWidth: 34
                        implicitHeight: 34
                        radius: 17
                        color: actCard.theme.accent

                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: actCard.mediaPlaying ? "‖" : "▶"
                            color: "#ffffff"
                            font {
                                family: actCard.theme.fonts.mono
                                pixelSize: 12
                                weight: Font.Bold
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (actCard.services?.media?.playPause)
                                    actCard.services.media.playPause();
                            }
                        }
                    }

                    // Next button
                    Rectangle {
                        implicitWidth: 28
                        implicitHeight: 28
                        radius: 14
                        color: nextMa.containsMouse ? actCard.theme.fg : actCard.theme.s1
                        border {
                            width: 1
                            color: nextMa.containsMouse ? actCard.theme.fg : actCard.theme.s3
                        }

                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "›"
                            color: nextMa.containsMouse ? actCard.theme.ink : actCard.theme.fg
                            font {
                                family: actCard.theme.fonts.mono
                                pixelSize: 14
                            }
                        }

                        MouseArea {
                            id: nextMa

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (actCard.services?.media?.next)
                                    actCard.services.media.next();
                            }
                        }
                    }
                }

                // Audio mute + interactive segmented volume bar
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        implicitWidth: 28
                        implicitHeight: 24
                        radius: 12
                        color: actCard.audioMuted ? actCard.theme.danger : (muteMa.containsMouse ? actCard.theme.fg : actCard.theme.s1)
                        border {
                            width: 1
                            color: actCard.audioMuted ? actCard.theme.danger : actCard.theme.s3
                        }

                        GlyphLabel {
                            anchors.centerIn: parent
                            text: actCard.audioMuted ? "×" : "v"
                            px: 9
                            color: actCard.audioMuted ? "#ffffff" : (muteMa.containsMouse ? actCard.theme.ink : actCard.theme.fg)
                        }

                        MouseArea {
                            id: muteMa

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (actCard.services?.audio?.toggleMute)
                                    actCard.services.audio.toggleMute();
                            }
                        }
                    }

                    Item {
                        id: volTrack

                        Layout.fillWidth: true
                        implicitHeight: 16

                        GlyphSegments {
                            anchors {
                                left: parent.left
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                            }
                            height: 8
                            count: 14
                            gap: 3
                            value: actCard.audioMuted ? 0 : actCard.audioVol
                            onColor: actCard.theme.fg
                            offColor: actCard.theme.s3
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onPressed: mouse => {
                                if (actCard.services?.audio?.setVolume && volTrack.width > 0)
                                    actCard.services.audio.setVolume(Math.max(0, Math.min(1, mouse.x / volTrack.width)));
                            }
                            onPositionChanged: mouse => {
                                if (pressed && actCard.services?.audio?.setVolume && volTrack.width > 0)
                                    actCard.services.audio.setVolume(Math.max(0, Math.min(1, mouse.x / volTrack.width)));
                            }
                        }
                    }

                    Text {
                        Layout.preferredWidth: 34
                        horizontalAlignment: Text.AlignRight
                        textFormat: Text.PlainText
                        text: `${Math.round(actCard.audioVol * 100)}%`
                        color: actCard.theme.grey
                        font {
                            family: actCard.theme.fonts.mono
                            pixelSize: 11
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: actCard.theme.s3
        }

        // Notifications header + open button
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            GlyphLabel {
                Layout.fillWidth: true
                text: actCard.notifCount > 0
                    ? `${actCard.tr("notifications")} · ${actCard.notifCount}`
                    : actCard.tr("notifications")
                px: 10
                color: actCard.theme.grey
            }

            Rectangle {
                radius: 12
                color: openNotifMa.containsMouse ? actCard.theme.fg : actCard.theme.s2
                border {
                    width: 1
                    color: openNotifMa.containsMouse ? actCard.theme.fg : actCard.theme.s3
                }
                implicitWidth: openNotifLbl.implicitWidth + 14
                implicitHeight: 22

                GlyphLabel {
                    id: openNotifLbl

                    anchors.centerIn: parent
                    text: actCard.tr("open")
                    px: 9
                    color: openNotifMa.containsMouse ? actCard.theme.ink : actCard.theme.fg
                }

                MouseArea {
                    id: openNotifMa

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (actCard.bus)
                            actCard.bus.open("notifications", actCard.screenName);
                    }
                }
            }
        }

        GlyphLabel {
            visible: actCard.recentNotifs.length === 0
            Layout.fillWidth: true
            text: actCard.tr("no recent notifications")
            px: 10
            color: actCard.theme.mute
        }

        Repeater {
            model: actCard.recentNotifs.length

            delegate: Rectangle {
                id: notifRow

                required property int index

                readonly property var entry: actCard.recentNotifs[notifRow.index] ?? ({})
                readonly property string iconKey: String(notifRow.entry?.appIcon || notifRow.entry?.appName || "")

                Layout.fillWidth: true
                implicitHeight: 48
                radius: 14
                color: notifMa.containsMouse ? actCard.theme.s3 : actCard.theme.s2
                border {
                    width: 1
                    color: actCard.theme.s3
                }

                MouseArea {
                    id: notifMa

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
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

                    GlyphAppIcon {
                        Layout.alignment: Qt.AlignVCenter
                        services: actCard.services
                        iconName: notifRow.iconKey
                        plateColor: actCard.theme.s1
                        borderColor: actCard.theme.s3
                        badgeSize: 26
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                text: String(notifRow.entry?.summary || notifRow.entry?.appName || "")
                                color: actCard.theme.fg
                                font {
                                    family: actCard.theme.fonts.ui
                                    pixelSize: 12
                                    weight: Font.Medium
                                }
                            }

                            GlyphLabel {
                                visible: String(notifRow.entry?.timeStr ?? "") !== ""
                                text: String(notifRow.entry?.timeStr ?? "")
                                px: 9
                                color: actCard.theme.grey
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            text: actCard.stripMarkup(String(notifRow.entry?.body ?? ""))
                            color: actCard.theme.grey
                            font {
                                family: actCard.theme.fonts.ui
                                pixelSize: 11
                            }
                        }
                    }
                }
            }
        }
    }
}
