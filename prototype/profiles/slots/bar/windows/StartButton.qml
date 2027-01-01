// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/StartButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/windows"

AppButton {
    id: root

    plate: Boolean(root.options?.get("plateSystem"))

    readonly property string picture: root.options?.get("startPicture") ?? "windows"
    readonly property string file: root.picture === "file" ? root.options.get("startFile") : ""
    // An own file that cannot be read gives the usual picture
    readonly property bool own: ["apps", "dots"].includes(root.picture) || (root.file !== "" && Boolean(ownPicture.item?.ready))

    iconName: root.own ? "" : "start-here"
    // Blue as shipped, else in the shades of the accent
    shade: root.own || Qt.colorEqual(Looks.accentBase, "#0078D4") ? "transparent" : Looks.accentBase

    Loader {
        id: ownPicture

        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        active: root.picture !== "windows"
        scale: root.down ? root.pressedScale : 1

        Behavior on scale {
            NumberAnimation {
                duration: Motion.time(150)
                easing.type: Easing.OutCubic
            }
        }

        sourceComponent: Item {
            readonly property bool ready: fromFile.status === Image.Ready

            Image {
                id: fromFile

                anchors.fill: parent
                source: root.file !== "" ? "file://" + root.file.split("/").map(encodeURIComponent).join("/") : ""
                sourceSize: Qt.size(96, 96)
                fillMode: Image.PreserveAspectFit
                mipmap: true
                asynchronous: true
            }
            FluentIcon {
                anchors.fill: parent
                visible: root.picture === "apps"
                icon: visible ? "apps" : ""
                color: root.fg
            }
            Loader {
                anchors.centerIn: parent
                scale: root.iconSize / 20
                active: root.picture === "dots"
                sourceComponent: DotMark {
                    dotColor: root.fg
                }
            }
        }
    }
    springBack: true
    slot: "launcher"
    tip: root.services.i18n.tr("Start")

    function page(text: string, name: string): var {
        return { text: root.services.i18n.tr(text), action: () => root.services.session.openSettings(name) };
    }

    // Win+X
    Connections {
        target: root.bus

        function onEvent(topic: string, screenName: string, payload: var): void {
            if (topic === `start.menu ${root.screenName}`)
                root.altAction();
        }
    }

    // As Windows 11 has it; no line without something behind it
    rows: [
        root.page("Installed apps", "installed-apps"),
        root.page("Power Options", "power"),
        root.page("System", "about"),
        root.page("Device Manager", "device-manager"),
        root.page("Network Connections", "network"),
        { text: root.services.i18n.tr("Disk Management"), action: () => root.services.session.execApp("diskManagement") },
        root.page("Computer Management", "computer-management"),
        { text: root.services.i18n.tr("Terminal"), action: () => root.services.session.execApp("terminal") },
        { text: root.services.i18n.tr("Terminal (Admin)"), action: () => root.services.session.execApp("adminTerminal") },
        { type: "separator" },
        { text: root.services.i18n.tr("Task Manager"), action: () => root.services.session.execApp("taskManager") },
        { text: root.services.i18n.tr("Settings"), action: () => root.services.session.execApp("settings") },
        { text: root.services.i18n.tr("File Explorer"), action: () => root.services.session.execApp("explorer") },
        {
            text: root.services.i18n.tr("Search"),
            action: () => root.bus.open("launcher", root.screenName)
        },
        { text: root.services.i18n.tr("Run"), action: () => root.bus.open("run", root.screenName) },
        { type: "separator" },
        {
            text: root.services.i18n.tr("Shut down or sign out"),
            children: root.services.session.offers(["logout", "suspend", "screenOff", "hibernate", "poweroff", "reboot"]).map(o => ({ text: o.text, action: o.run }))
        },
        { text: root.services.i18n.tr("Desktop"), action: () => root.services.wm.showDesktop() }
    ]
}
