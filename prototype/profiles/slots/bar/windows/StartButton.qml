// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/StartButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

AppButton {
    id: root

    plate: Boolean(root.options?.get("plateSystem"))

    required property var services
    required property var bus
    required property string screenName
    property bool barAtBottom: true
    property string openSlot: ""

    readonly property string picture: root.options?.get("startPicture") ?? "windows"
    readonly property string file: root.picture === "file" ? root.options.get("startFile") : ""
    // An own file that cannot be read gives the usual picture
    readonly property bool own: root.picture === "apps" || (root.picture === "dots" ? dots.status === Loader.Ready : root.file !== "" && ownPicture.status === Image.Ready)

    iconName: root.own ? "" : "start-here"
    // Blue as shipped, else in the shades of the accent
    shade: root.own || Qt.colorEqual(Looks.accentBase, "#0078D4") ? "transparent" : Looks.accentBase

    Item {
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        scale: root.down ? root.pressedScale : 1

        Behavior on scale {
            NumberAnimation {
                duration: 150
                easing.type: Easing.OutCubic
            }
        }

        Image {
            id: ownPicture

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
        // The mark of the nothing style, when that style is there
        Loader {
            id: dots

            anchors.centerIn: parent
            scale: root.iconSize / 20
            active: root.picture === "dots"
            source: Qt.resolvedUrl("../../../styles/nothing/DotMark.qml")
            onLoaded: item.dotColor = Qt.binding(() => root.fg)
        }
    }
    springBack: true
    checked: root.openSlot === "launcher"

    onHoveredChanged: root.bus.emit("slot.soon", root.screenName, { slot: "launcher", soon: root.hovered })
    onClicked: root.bus.toggle("launcher", root.screenName)

    altAction: () => {
        contextMenu.toggle();
    }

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

    BarToolTip {
        barAtBottom: root.barAtBottom
        text: root.services.i18n.tr("Start")
        extraVisibleCondition: root.shouldShowTooltip && !root.checked && !contextMenu.active
    }

    BarMenu {
        id: contextMenu

        anchorItem: root
        barAtBottom: root.barAtBottom
        // As Windows 11 has it; no line without something behind it
        model: [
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
                action: () => {
                    root.bus.open("launcher", root.screenName);
                    root.bus.emit("launcher.focusSearch", root.screenName, null);
                }
            },
            { text: root.services.i18n.tr("Run"), action: () => root.bus.open("run", root.screenName) },
            { type: "separator" },
            {
                text: root.services.i18n.tr("Shut down or sign out"),
                children: [
                    { text: root.services.i18n.tr("Sign out"), action: () => root.services.session.logout() },
                    ...(root.services.session.canSuspend ? [{ text: root.services.i18n.tr("Sleep"), action: () => root.services.session.suspend() }] : []),
                    ...(root.services.session.canHibernate ? [{ text: root.services.i18n.tr("Hibernate"), action: () => root.services.session.hibernate() }] : []),
                    { text: root.services.i18n.tr("Shut down"), action: () => root.services.session.poweroff() },
                    { text: root.services.i18n.tr("Restart"), action: () => root.services.session.reboot() }
                ]
            },
            { text: root.services.i18n.tr("Desktop"), action: () => root.services.wm.showDesktop() }
        ]
    }
}
