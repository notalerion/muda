//@ pragma UseQApplication
//@ pragma AppId muda-system
//@ pragma ShellId muda-system
// SPDX-License-Identifier: GPL-3.0-or-later
// System Properties, the small classic window behind "Advanced system settings".
// Opens at a tab with app:name, app:hardware, app:advanced or app:remote (see open).
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io
import "kit"
import "properties"

ShellRoot {
    Frame {
        id: window

        readonly property var sheet: dark ? ({ page: "#2b2b2b", field: "#1f1f1f", line: "#3d3d3d", button: "#333333", buttonHover: "#3d3d3d", buttonPressed: "#2a2a2a", disabled: "#2a2a2a", edge: "#5a5a5a", edgeOff: "#3a3a3a" })
            : ({ page: "#ffffff", field: "#ffffff", line: "#dcdcdc", button: "#fdfdfd", buttonHover: "#e0eef9", buttonPressed: "#cce4f7", disabled: "#f5f5f5", edge: "#d0d0d0", edgeOff: "#e5e5e5" })
        readonly property var tabs: [
            { id: "name", text: window.tr("Computer Name") },
            { id: "hardware", text: window.tr("Hardware") },
            { id: "advanced", text: window.tr("Advanced") },
            { id: "remote", text: window.tr("Remote") }
        ]
        property string tab: {
            const asked = String(JSON.parse(Quickshell.env("MUDA_TWIN_FILES") || "[]")[0] ?? "").replace("app:", "");
            return ["name", "hardware", "advanced", "remote"].includes(asked) ? asked : "name";
        }
        property string host: ""
        property string described: ""
        property bool renaming: false
        property bool closeAfter: false
        readonly property bool nameGood: /^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$/.test(hostField.text)
        readonly property bool dirty: aboutField.text !== described || (renaming && hostField.text !== host && nameGood)

        // The shell opens the page in Settings
        function settings(page: string): void {
            Quickshell.execDetached(["hyprctl", "eval", `hl.dispatch(hl.dsp.event("muda-shell>>settings>>${page}"))`]);
        }

        function save(close: bool): void {
            window.closeAfter = close;
            if (!window.dirty) {
                if (close)
                    Qt.quit();
                return;
            }
            // hostnamectl asks for the password itself
            const jobs = [];
            if (window.renaming && window.nameGood && hostField.text !== window.host)
                jobs.push(["hostnamectl", "set-hostname", "--static", "--", hostField.text]);
            if (aboutField.text !== window.described)
                jobs.push(["hostnamectl", "set-hostname", "--pretty", "--", aboutField.text]);
            writer.jobs = jobs;
            writer.next();
        }

        name: tr("System Properties")
        plainTitle: false
        titleItems: [
            Words {
                x: 10
                width: parent.width - 14
                height: parent.height
                verticalAlignment: Text.AlignVCenter
                ui: window
                text: window.name
            }
        ]
        iconName: ""
        base: dark ? "#202020" : "#f0f0f0"
        captions: ["close"]
        implicitWidth: 412
        implicitHeight: 466
        minimumSize: Qt.size(412, 466)
        maximumSize: Qt.size(412, 466)

        Process {
            id: reader

            running: true
            command: ["hostnamectl", "--json=short"]
            stdout: StdioCollector {
                onStreamFinished: {
                    let got = {};
                    try {
                        got = JSON.parse(text);
                    } catch (e) {}
                    window.host = got.StaticHostname || got.Hostname || kernelName.text().trim();
                    window.described = got.PrettyHostname || "";
                    window.renaming = false;
                    hostField.text = window.host;
                    aboutField.text = window.described;
                }
            }
        }

        FileView {
            id: kernelName

            path: "/proc/sys/kernel/hostname"
            blockLoading: true
        }

        Process {
            id: writer

            property var jobs: []

            function next(): void {
                if (!jobs.length) {
                    if (window.closeAfter)
                        Qt.quit();
                    else
                        reader.running = true;
                    return;
                }
                command = jobs[0];
                jobs = jobs.slice(1);
                running = true;
            }

            onExited: code => { // qmllint disable signal-handler-parameters
                if (code === 0)
                    return Qt.callLater(next);
                jobs = [];
                question.ask({ title: window.name, body: window.tr("The name was not changed."), answers: [[window.tr("OK"), null]] });
            }
        }

        FocusScope {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: Qt.quit()
            Keys.onReturnPressed: window.save(true)
            Keys.onPressed: event => {
                if (event.modifiers & Qt.ControlModifier && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
                    const at = window.tabs.findIndex(t => t.id === window.tab);
                    window.tab = window.tabs[(at + (event.key === Qt.Key_Tab ? 1 : window.tabs.length - 1)) % window.tabs.length].id;
                    event.accepted = true;
                }
            }

            Rectangle {
                id: page

                x: 7
                y: 27
                width: parent.width - 14
                height: parent.height - 27 - 39
                color: window.sheet.page
                border.color: window.sheet.line
            }

            Row {
                x: 9
                y: 6

                Repeater {
                    model: window.tabs

                    Item {
                        id: tabItem

                        required property var modelData
                        readonly property bool on: window.tab === modelData.id

                        width: tabText.implicitWidth + 13
                        height: 22
                        z: on ? 1 : 0

                        Rectangle {
                            x: tabItem.on ? -2 : 0
                            y: tabItem.on ? -2 : 0
                            width: parent.width + (tabItem.on ? 4 : 1)
                            height: tabItem.on ? 25 : 22
                            topLeftRadius: 3
                            topRightRadius: 3
                            color: tabItem.on ? window.sheet.page : tabMouse.containsMouse ? window.sheet.buttonHover : window.base
                            border.color: window.sheet.line
                        }

                        // The chosen tab and its page are one sheet
                        Rectangle {
                            visible: tabItem.on
                            x: -1
                            y: 20
                            width: parent.width + 2
                            height: 4
                            color: window.sheet.page
                        }

                        Words {
                            id: tabText

                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: tabItem.on ? -1 : 0
                            ui: window
                            text: tabItem.modelData.text
                        }

                        MouseArea {
                            id: tabMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: window.tab = tabItem.modelData.id
                        }
                    }
                }
            }

            // --- Computer Name ---
            Column {
                visible: window.tab === "name"
                x: page.x + 14
                y: page.y + 16
                width: page.width - 28
                spacing: 14

                Words {
                    width: parent.width
                    wrapMode: Text.Wrap
                    ui: window
                    text: window.tr("The following information identifies your computer on the network.")
                }

                Line {
                    name: window.tr("Computer description:")

                    Field {
                        id: aboutField

                        anchors.fill: parent
                    }
                }

                Line {
                    name: window.tr("Full computer name:")

                    Words {
                        visible: !window.renaming
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        ui: window
                        text: window.host
                    }

                    Field {
                        id: hostField

                        anchors.fill: parent
                        visible: window.renaming
                        limit: 63
                        wrong: !window.nameGood
                    }
                }

                Item {
                    width: parent.width
                    height: 40

                    Words {
                        width: parent.width - change.width - 16
                        wrapMode: Text.Wrap
                        ui: window
                        text: window.tr("To rename this computer, click Change.")
                    }

                    PushButton {
                        id: change

                        anchors.right: parent.right
                        ui: window
                        enabled: !window.renaming
                        text: window.tr("Change...")
                        onClicked: {
                            window.renaming = true;
                            hostField.take();
                        }
                    }
                }
            }

            // --- Hardware ---
            Column {
                visible: window.tab === "hardware"
                x: page.x + 12
                y: page.y + 14
                width: page.width - 24
                spacing: 12

                Group {
                    name: window.tr("Device Manager")
                    about: window.tr("The Device Manager lists all the hardware devices installed on your computer, with their drivers.")
                    button: window.tr("Device Manager")
                    onClicked: window.settings("device-manager")
                }

                Group {
                    name: window.tr("Printers")
                    about: window.tr("Add printers, choose the default one and see what waits to be printed.")
                    button: window.tr("Printers & scanners")
                    onClicked: window.settings("printers")
                }
            }

            // --- Advanced ---
            Column {
                visible: window.tab === "advanced"
                x: page.x + 12
                y: page.y + 14
                width: page.width - 24
                spacing: 12

                Group {
                    name: window.tr("Performance")
                    about: window.tr("Visual effects: animations and transparency")
                    button: window.tr("Settings...")
                    onClicked: window.settings("accessibility")
                }

                Group {
                    name: window.tr("User Profiles")
                    about: window.tr("Your account, its picture and how you sign in")
                    button: window.tr("Settings...")
                    onClicked: window.settings("accounts")
                }

                Group {
                    name: window.tr("Startup")
                    about: window.tr("Apps that start when you sign in")
                    button: window.tr("Settings...")
                    onClicked: window.settings("startup")
                }
            }

            // --- Remote ---
            Column {
                visible: window.tab === "remote"
                x: page.x + 12
                y: page.y + 14
                width: page.width - 24

                Group {
                    name: window.tr("Shared desk")
                    about: window.tr("Use one mouse and keyboard, the clipboard and files across your computers.")
                    button: window.tr("Settings...")
                    onClicked: window.settings("shared-desk")
                }
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 7
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                spacing: 6

                PushButton {
                    ui: window
                    first: true
                    text: window.tr("OK")
                    onClicked: window.save(true)
                }

                PushButton {
                    ui: window
                    text: window.tr("Cancel")
                    onClicked: Qt.quit()
                }

                PushButton {
                    ui: window
                    enabled: window.dirty && !writer.running
                    text: window.tr("Apply")
                    onClicked: window.save(false)
                }
            }

            Question {
                id: question

                ui: window
            }
        }

        component Line: Item {
            id: line

            property string name
            default property alias content: place.data

            width: parent?.width ?? 0
            height: 23

            Words {
                anchors.verticalCenter: parent.verticalCenter
                width: 132
                ui: window
                text: line.name
            }

            Item {
                id: place

                x: 138
                width: parent.width - 138
                height: parent.height
            }
        }

        component Field: Rectangle {
            id: field

            property alias text: input.text
            property int limit: 120
            property bool wrong: false

            function take(): void {
                input.forceActiveFocus();
                input.selectAll();
            }

            radius: 3
            color: window.sheet.field
            border.color: field.wrong ? "#c42b1c" : window.sheet.edge

            // Blue line under the field that is being written in
            Rectangle {
                visible: input.activeFocus
                anchors.bottom: parent.bottom
                x: 1
                width: parent.width - 2
                height: 2
                radius: 1
                color: window.accentColor
            }

            TextInput {
                id: input

                anchors.fill: parent
                anchors.leftMargin: 5
                anchors.rightMargin: 5
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                selectByMouse: true
                activeFocusOnTab: true
                maximumLength: field.limit
                color: window.text
                selectionColor: window.accentColor
                selectedTextColor: window.accentInk
                font.family: window.font
                font.pixelSize: 12
                renderType: Text.NativeRendering

                HoverHandler {
                    cursorShape: Qt.IBeamCursor
                }
            }
        }

        // A frame with its name in the upper line, as the classic dialogs have it
        component Group: Item {
            id: group

            property string name
            property string about
            property string button

            signal clicked

            width: parent?.width ?? 0
            height: 98

            Rectangle {
                y: 7
                width: parent.width
                height: parent.height - 7
                radius: 3
                color: "transparent"
                border.color: window.sheet.line
            }

            Rectangle {
                x: 8
                width: title.width + 6
                height: 15
                color: window.sheet.page

                Words {
                    id: title

                    x: 3
                    ui: window
                    text: group.name
                }
            }

            Words {
                x: 12
                y: 24
                width: parent.width - 24
                wrapMode: Text.Wrap
                ui: window
                text: group.about
            }

            PushButton {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                ui: window
                text: group.button
                onClicked: group.clicked()
            }
        }
    }
}
