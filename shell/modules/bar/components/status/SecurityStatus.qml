// SPDX-License-Identifier: GPL-3.0-or-later
// The shield, once a mode was chosen; beside it the camera, microphone or screen while a program uses it: a click names the program
import QtQuick
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus

Column {
    id: root

    required property color colour
    readonly property var security: SettingsKit.services?.security ?? null
    readonly property string talking: SettingsKit.services?.talkKey?.sentence ?? ""
    readonly property string unheard: SettingsKit.services?.silentMicrophone?.sentence ?? ""
    readonly property var kinds: [...new Set([...(root.security?.recording ?? []).map(r => r.kind), ...(root.talking || root.unheard ? ["microphone"] : [])])]

    visible: root.kinds.length > 0 || (root.security?.level ?? "none") !== "none"
    spacing: Tokens.spacing.extraSmall

    Repeater {
        model: root.kinds

        MaterialIcon {
            fontStyle: Tokens.font.icon.medium
            required property string modelData
            readonly property bool talks: modelData === "microphone" && root.talking !== ""

            anchors.horizontalCenter: parent.horizontalCenter
            text: ({ camera: "videocam", microphone: talks ? "record_voice_over" : root.unheard ? "mic_off" : "mic", screen: "screen_share" })[modelData] ?? "visibility"
            color: talks ? Colours.palette.primary : Colours.palette.error
            fill: 1
            Accessible.role: Accessible.StaticText
            Accessible.name: modelData === "microphone" ? root.talking || root.unheard : ""

            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                cursorShape: Qt.PointingHandCursor
                onClicked: SettingsKit.services.privacy.openAccess(parent.modelData)
            }
        }
    }

    MaterialIcon {
        fontStyle: Tokens.font.icon.medium
        anchors.horizontalCenter: parent.horizontalCenter
        animate: true
        visible: (root.security?.level ?? "none") !== "none"
        text: root.security?.level === "amber" ? "gpp_maybe" : root.security?.current?.icon ?? "shield"
        color: root.security?.level === "amber" ? Colours.palette.error : root.colour
        fill: 1
    }
}
