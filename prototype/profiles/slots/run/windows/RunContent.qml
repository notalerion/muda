// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/windows"

PanelView {
    id: root

    required property var services

    readonly property var run: root.services.run
    // What people type in Windows, and which application of the style it is
    readonly property var known: ({
            cmd: "terminal",
            wt: "terminal",
            powershell: "terminal",
            notepad: "text-editor",
            calc: "calculator",
            explorer: "files",
            mspaint: "paint",
            snippingtool: "screenshots",
            diskmgmt: "disks",
            iexplore: "web-browser",
            msedge: "web-browser"
        })
    property string missing: ""

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function finish(typed: string): void {
        root.run.remember(typed);
        root.closeRequested();
    }

    function submit(): void {
        const typed = input.text.trim();
        if (typed === "" || root.run.busy)
            return;
        list.visible = false;
        const word = typed.toLowerCase().replace(/\.(exe|msc|cpl)$/, "");
        if (word === "taskmgr") {
            root.services.session.execApp("taskManager");
            root.finish(typed);
        } else if (word === "control" || word.startsWith("ms-settings:")) {
            root.services.session.openSettings(word.slice("ms-settings:".length));
            root.finish(typed);
        } else if (!root.launch(typed, e => root.known[word] !== undefined && e.role === root.known[word])) {
            root.run.open(typed);
        }
    }

    function launch(typed: string, wanted: var): bool {
        const app = (root.services.apps.entries ?? []).find(wanted);
        if (!app)
            return false;
        root.services.apps.launch(app.id);
        root.finish(typed);
        return true;
    }

    motion: way
    firstFocus: input
    onOpening: root.run.refresh()

    Keys.onEscapePressed: event => {
        event.accepted = root.missing !== "";
        root.missing = "";
    }

    PanelMotion {
        id: way

        fadeOnly: true
    }

    Connections {
        target: root.run

        function onOpened(ok: bool, text: string): void {
            if (ok)
                root.closeRequested();
            // A name as Start shows it, such as "Calculator"
            else if (!root.launch(text, e => String(e.name).toLowerCase() === text.toLowerCase()))
                root.missing = text;
        }

        function onHistoryChanged(): void {
            if (input.text === "" && root.run.history.length > 0) {
                input.text = root.run.history[0];
                input.selectAll();
            }
        }

        function onChosen(path: string): void {
            input.text = /\s/.test(path) ? `"${path}"` : path;
            input.forceActiveFocus();
        }
    }

    DialogFrame {
        id: box

        x: 12
        opacity: way.fade
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        width: 413
        fieldHeight: 118
        title: root.tr("Run")
        icon: root.services.apps.iconNamed("system-run")
        onClosed: root.closeRequested()

        field: [
            Image {
                x: 14
                y: 20
                width: 32
                height: 32
                sourceSize: Qt.size(64, 64)
                source: box.icon
            },
            WText {
                x: 60
                y: 18
                width: parent.width - 74
                wrapMode: Text.WordWrap
                text: root.tr("Type the name of a program, folder, document, or Internet resource, and it will be opened for you.")
            },
            WText {
                x: 14
                y: 75
                text: root.tr("Open:")
            },
            Rectangle {
                id: combo

                x: 60
                y: 70
                width: parent.width - 74
                height: 26
                color: Looks.contrast ? Looks.colors.inputBg : Looks.dark ? "#383838" : "#FFFFFF"
                radius: 2
                border.width: 1
                border.color: input.activeFocus ? Looks.colors.accent : Looks.contrast ? Looks.colors.line : Looks.dark ? "#9B9B9B" : "#7A7A7A"

                TextInput {
                    id: input

                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 24
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    focus: true
                    selectByMouse: true
                    color: Looks.colors.fg
                    selectionColor: Looks.colors.accent
                    selectedTextColor: Looks.colors.accentFg
                    font.family: Looks.font.family.ui
                    font.pixelSize: Looks.text(12)
                    KeyNavigation.tab: ok

                    onAccepted: {
                        if (list.visible)
                            list.visible = false;
                        else
                            root.submit();
                    }
                    Keys.onEscapePressed: event => {
                        event.accepted = list.visible;
                        list.visible = false;
                    }
                    Keys.onDownPressed: root.step(1)
                    Keys.onUpPressed: root.step(-1)

                    HoverHandler {
                        cursorShape: Qt.IBeamCursor
                    }
                }

                FluentIcon {
                    anchors.right: parent.right
                    anchors.rightMargin: 7
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: 10
                    icon: "chevron-down"
                    genuine: true
                }

                MouseArea {
                    anchors.right: parent.right
                    width: 24
                    height: parent.height
                    onClicked: list.visible = !list.visible && root.run.history.length > 0
                }
            }
        ]

        buttons: [
            DialogButton {
                id: ok

                primary: true
                enabled: input.text.trim() !== "" && !root.run.busy
                text: root.tr("OK")
                KeyNavigation.tab: cancel
                onClicked: root.submit()
            },
            DialogButton {
                id: cancel

                text: root.tr("Cancel")
                KeyNavigation.tab: browse
                onClicked: root.closeRequested()
            },
            DialogButton {
                id: browse

                text: root.tr("Browse...")
                KeyNavigation.tab: input
                onClicked: root.run.browse()
            }
        ]
    }

    // The up and down keys walk through the history, as in Windows
    function step(by: int): void {
        const all = root.run.history;
        const next = Math.max(0, Math.min(all.length - 1, all.indexOf(input.text) + by));
        if (all.length > 0) {
            input.text = all[next];
            input.selectAll();
        }
    }

    Rectangle {
        id: list

        readonly property int rows: Math.min(8, root.run.history.length)

        visible: false
        x: box.x + 61
        y: box.y + 31 + 70 - height
        width: 337
        height: list.rows * Looks.text(22) + 2
        color: Looks.contrast ? Looks.colors.inputBg : Looks.dark ? "#383838" : "#FFFFFF"
        border.width: 1
        border.color: Looks.contrast ? Looks.colors.line : Looks.dark ? "#9B9B9B" : "#7A7A7A"

        ListView {
            anchors.fill: parent
            anchors.margins: 1
            clip: true
            model: root.run.history

            delegate: Rectangle {
                id: line

                required property string modelData

                width: ListView.view.width
                height: Looks.text(22)
                color: lineArea.containsMouse ? Looks.colors.accent : "transparent"

                WText {
                    x: 5
                    width: parent.width - 10
                    height: parent.height
                    elide: Text.ElideRight
                    text: line.modelData
                    color: lineArea.containsMouse ? Looks.colors.accentFg : Looks.colors.fg
                }

                MouseArea {
                    id: lineArea

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        input.text = line.modelData;
                        list.visible = false;
                        input.forceActiveFocus();
                    }
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        visible: root.missing !== ""
    }

    // Nothing of that name
    DialogFrame {
        visible: root.missing !== ""
        x: box.x + 30
        anchors.bottom: box.top
        anchors.bottomMargin: -60
        width: 420
        fieldHeight: 84
        title: root.missing
        onClosed: root.missing = ""
        onVisibleChanged: (visible ? sorry : input).forceActiveFocus()

        field: [
            Image {
                x: 20
                y: 24
                width: 32
                height: 32
                sourceSize: Qt.size(64, 64)
                source: root.services.apps.iconNamed("dialog-error")
            },
            WText {
                x: 68
                width: parent.width - 88
                height: parent.height
                wrapMode: Text.Wrap
                maximumLineCount: 4
                elide: Text.ElideRight
                text: root.tr("Cannot find '%1'. Make sure you typed the name correctly, and then try again.").replace("%1", () => root.missing)
            }
        ]

        buttons: DialogButton {
            id: sorry

            primary: true
            text: root.tr("OK")
            KeyNavigation.tab: sorry
            KeyNavigation.backtab: sorry
            onClicked: root.missing = ""
        }
    }
}
