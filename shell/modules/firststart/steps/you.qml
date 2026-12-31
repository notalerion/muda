// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets
import Caelestia.I18n
import qs.modules.firststart
import qs.modules.look
import qs.services
import qs.utils

Item {
    id: page

    required property FirstStart start
    readonly property var people: page.start.all.accounts
    readonly property bool can: page.people.state === "on" && !page.people.busy
    property string picture: ""

    Connections {
        target: page.people

        function onChosen(path: string): void {
            page.picture = Paths.address(path);
        }
    }

    Row {
        spacing: 32

        Item {
            width: 220
            height: 220

            Rectangle {
                anchors.fill: parent
                visible: page.picture === ""
                radius: width / 2
                color: Look.card
                border.width: 1
                border.color: Look.fieldLine

                LookIcon {
                    anchors.centerIn: parent
                    visible: UserPicture.source === ""
                    name: "person"
                    color: Look.subfg
                    size: 96
                }
            }
            ClippingRectangle {
                anchors.fill: parent
                visible: page.picture === "" && UserPicture.source !== ""
                radius: width / 2
                color: "transparent"

                Image {
                    anchors.fill: parent
                    source: UserPicture.source
                    sourceSize: Qt.size(440, 440)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }
            Loader {
                id: crop

                readonly property string wanted: page.picture

                anchors.fill: parent
                active: wanted !== ""
                source: page.people.cropper

                Binding {
                    target: crop.item
                    property: "source"
                    value: crop.wanted
                }
                Binding {
                    target: crop.item
                    property: "shade"
                    value: Look.bg
                }
                Binding {
                    target: crop.item
                    property: "enabled"
                    value: page.picture !== ""
                }
            }
        }
        Column {
            width: 360
            spacing: 12

            LookText {
                text: Tr.tr("Name")
            }
            LookField {
                id: name

                width: parent.width
                enabled: page.can
                text: page.people.me?.fullName || page.people.me?.name || ""
                onAccepted: page.people.setName(text.trim())
                input.onEditingFinished: {
                    if (text.trim() !== "" && text.trim() !== (page.people.me?.fullName || page.people.me?.name))
                        page.people.setName(text.trim());
                }
            }
            Row {
                spacing: 8

                LookButton {
                    visible: page.picture === ""
                    enabled: page.can
                    text: Tr.tr("Choose a picture")
                    onClicked: page.people.choosePicture()
                }
                LookButton {
                    visible: page.picture === "" && page.people.camera !== ""
                    enabled: page.can
                    text: Tr.tr("Take a photo")
                    onClicked: page.people.takePhoto()
                }
                LookButton {
                    visible: page.picture !== ""
                    primary: true
                    text: Tr.tr("Use this picture")
                    onClicked: crop.item.save(file => {
                        page.people.setPicture(file);
                        page.picture = "";
                    })
                }
                LookButton {
                    visible: page.picture !== ""
                    text: Tr.tr("Cancel")
                    onClicked: page.picture = ""
                }
            }
            LookText {
                width: parent.width
                soft: true
                text: page.picture !== "" ? Tr.tr("Drag to move, turn the wheel to zoom") : ""
            }
            LookText {
                width: parent.width
                color: Look.bad
                text: Tr.tr(page.people.error)
            }
        }
    }
}
