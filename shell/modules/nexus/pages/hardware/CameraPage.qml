// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at ControllersPage.qml and at the camera page of Windows 11. See oneself before a call
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var camera: SettingsKit.services?.camera ?? null
    readonly property bool on: root.camera !== null && root.camera.watching !== ""
    readonly property bool inFront: Window.active

    title: Tr.tr("Camera")
    isSubPage: true
    onInFrontChanged: {
        if (!root.inFront)
            root.camera?.stop();
    }
    Component.onCompleted: root.camera?.hold(true)
    Component.onDestruction: root.camera?.hold(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true

            InfoRow {
                visible: Boolean(root.camera?.known) && root.camera.cameras.length === 0
                icon: "videocam"
                label: root.camera?.denied ? Tr.tr("This account may not use the camera") : Tr.tr("No camera found")
                subtext: root.camera?.denied ? "" : Tr.tr("Plug one in, or use your phone as one. Some computers have a key or a slider that takes the camera away.")
            }

            ChoiceRow {
                visible: (root.camera?.cameras.length ?? 0) > 1
                icon: "camera"
                label: Tr.tr("Camera")
                choices: root.camera?.choices ?? []
                value: root.camera?.shown ?? ""
                onPicked: value => root.camera.watch(value)
            }

            RowButton {
                visible: (root.camera?.cameras.length ?? 0) > 0
                icon: "videocam"
                text: root.on ? Tr.tr("Turn the camera off") : Tr.tr("Show the picture")
                subtext: root.camera?.cameras.find(c => c.id === root.camera.shown)?.name ?? ""
                onClicked: root.on ? root.camera.stop() : root.camera.watch(root.camera.shown)
            }
        }

        NoteText {
            bad: true
            text: root.camera?.error || (root.camera?.covered ? Tr.tr("The camera is covered, or its key has switched it off.") : "")
        }

        StyledRect {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            implicitHeight: width * 9 / 16
            visible: root.on
            radius: SettingsKit.numberValue("cardRadius", Tokens.rounding.large)
            color: "black"
            clip: true

            StyledText {
                anchors.centerIn: parent
                visible: !picture.item?.drawn
                color: "white"
                text: Tr.tr("The camera starts...")
            }

            Loader {
                id: picture

                readonly property bool on: root.on

                anchors.fill: parent
                onOnChanged: {
                    if (picture.on)
                        picture.setSource("CameraPicture.qml", { service: root.camera });
                    else
                        picture.source = "";
                }
            }
        }

        NoteText {
            visible: root.on
            text: Tr.tr("Only you see this, as in a mirror. Nothing is kept, and it ends when you leave this window, and after two minutes.")
        }
    }
}
