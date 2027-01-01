// Adapted from end-4/dots-hyprland (waffle/actionCenter/MediaPaneContent.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import "../../../styles/windows"

Rectangle {
    id: root

    readonly property var media: Looks.services?.media ?? null
    readonly property var stopAfter: root.media?.stopAfter ?? null

    implicitHeight: 128 + Looks.text(48)
    implicitWidth: 358
    color: Looks.colors.bgPanelBody

    Column {
        anchors {
            fill: parent
            leftMargin: 23
            rightMargin: 23
            topMargin: 16
            bottomMargin: 20
        }
        spacing: 25

        RowLayout {
            anchors {
                left: parent.left
                right: parent.right
            }
            spacing: 8

            FluentIcon {
                genuine: true
                implicitSize: 16
                icon: "music-note-2"
                monochrome: true
            }

            WText {
                Layout.fillWidth: true
                text: root.media?.identity || Looks.tr("Media")
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideRight
            }

            Item {
                visible: Boolean(root.stopAfter?.offered)
                Layout.preferredWidth: stopButton.implicitWidth
                Layout.preferredHeight: 16

                StopAfterButton {
                    id: stopButton

                    anchors.centerIn: parent
                    stopAfter: root.stopAfter
                    says: root.stopAfter?.on ? `${root.stopAfter.status}, ${Looks.tr("Click to turn it off")}` : root.stopAfter?.status ?? ""
                }
            }
        }

        RowLayout {
            anchors {
                left: parent.left
                right: parent.right
            }
            spacing: 16

            ColumnLayout {
                id: trackInfo

                Layout.fillWidth: true
                spacing: 0

                WText {
                    Layout.fillWidth: true
                    font.weight: Looks.font.weight.strong
                    font.pixelSize: Looks.font.pixelSize.large
                    elide: Text.ElideRight
                    text: StringUtils.cleanMusicTitle(root.media?.title ?? "") || Looks.tr("Unknown Title")
                }

                WText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    color: Looks.colors.subfg
                    text: root.media?.artist || Looks.tr("Unknown Artist")
                }
            }

            Item {
                Layout.preferredWidth: 58
                Layout.preferredHeight: Math.max(48, trackInfo.implicitHeight)
                visible: (root.media?.artUrl ?? "") !== ""

                StyledImage {
                    id: artImage

                    anchors.fill: parent
                    asynchronous: true
                    cache: false
                    source: root.visible ? (root.media?.artUrl ?? "") : ""
                    sourceSize: Qt.size(116, 116)
                    fillMode: Image.PreserveAspectCrop

                    layer.enabled: root.visible && artImage.status === Image.Ready
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: artMask
                    }
                }

                Rectangle {
                    id: artMask

                    anchors.fill: parent
                    radius: Looks.radius.medium
                    visible: false
                    layer.enabled: artImage.layer.enabled
                }
            }
        }

        RowLayout {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 26

            MediaControlButton {
                iconName: "previous"
                onClicked: root.media.previous()
            }

            MediaControlButton {
                readonly property bool isPlaying: Boolean(root.media?.playing)

                iconName: isPlaying ? "pause" : "play"
                onClicked: root.media.playPause()
            }

            MediaControlButton {
                iconName: "next"
                onClicked: root.media.next()
            }
        }
    }

    component MediaControlButton: WBorderlessButton {
        id: controlButton

        required property string iconName

        implicitHeight: 40
        implicitWidth: 40

        contentItem: Item {
            FluentIcon {
                anchors.centerIn: parent
                icon: controlButton.iconName
                genuine: true
                filled: true
                implicitSize: 16
            }
        }
    }
}
