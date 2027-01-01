// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at AllowQuestion of shell/pieces/desktop, which lives in the shell and needs its skin; made of the parts of this window, as using.qml
import QtQuick
import QtQuick.Layouts
import "../parts"

Tool {
    id: program

    property var about: ({ kind: "", name: "", fault: "", with: [] })
    property bool keeping: false
    readonly property bool starts: program.about.kind === "appimage" && program.about.fault === ""
    readonly property bool foreign: ["windows", "package", "reference"].includes(program.about.kind)

    readonly property var says: ({
            appimage: [Desk.tr("%1 comes from the internet. Start it?"), Desk.tr("A program can read and change your files. Start it only when you trust the page it is from. You are asked once for this file.")],
            windows: [Desk.tr("This is a program for Windows"), Desk.tr("%1 does not start on this computer by itself. The Store may have the same program, or one like it.")],
            package: [Desk.tr("This is for another Linux"), Desk.tr("%1 is made for a different system and cannot be installed here. The Store may have the same program.")],
            reference: [Desk.tr("This program is not from Flathub"), Desk.tr("%1 leads to a source that the Store does not use. The Store may have the same program.")],
            gone: [Desk.tr("The program is not there any more"), Desk.tr("%1 was moved or deleted.")]
        })[program.about.kind] ?? ["", ""]

    function done(answer: var): void {
        if (answer.ok)
            Qt.quit();
    }

    title: Desk.tr("Downloaded program")
    size: Qt.size(540, 300)
    showsFiles: false
    Component.onCompleted: Desk.ask("program-about", {}, a => {
        if (!a.ok)
            return;
        program.about = a;
        cancel.forceActiveFocus();
    })

    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 16

        Image {
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: 48
            Layout.preferredHeight: 48
            sourceSize: Qt.size(96, 96)
            source: Pictures.generic
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: 8

            Word {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                maximumLineCount: 3
                font.pixelSize: Style.shape.text + 4
                font.weight: Font.DemiBold
                text: program.about.fault ? Desk.tr("%1 cannot start").replace("%1", () => program.about.name) : program.says[0].replace("%1", () => program.about.name)
            }

            Word {
                Layout.fillWidth: true
                soft: true
                wrapMode: Text.Wrap
                maximumLineCount: 4
                text: program.about.fault || program.says[1].replace("%1", () => program.about.name)
            }
        }
    }

    Tick {
        visible: program.starts || program.about.kept === true
        enabled: !program.keeping
        text: Desk.tr("Keep in Start")
        on: program.about.kept === true
        onOnChanged: {
            if (program.keeping || on === program.about.kept)
                return;
            const wanted = on;
            program.keeping = true;
            Desk.ask(wanted ? "program-keep" : "program-drop", {}, a => {
                if (a.ok)
                    program.about = Object.assign({}, program.about, { kept: wanted });
                else
                    on = program.about.kept;
                program.keeping = false;
            });
        }
    }

    Foot {
        go: program.starts ? Desk.tr("Start") : program.foreign ? Desk.tr("Look for it in the Store") : ""
        ready: !program.keeping
        onDone: Desk.work(program.starts ? "program-start" : "program-store", { seen: program.about.seen })

        Repeater {
            model: program.about.with

            Push {
                required property var modelData

                text: Desk.tr("Open with %1").arg(modelData.name)
                onClicked: Desk.ask("program-with", { with: modelData.id }, program.done)
            }
        }

        Push {
            visible: program.about.kind === "package" && program.about.archive === true
            text: Desk.tr("Look inside")
            onClicked: Desk.ask("program-inside", {}, program.done)
        }

        Push {
            id: cancel

            text: program.starts ? Desk.tr("Cancel") : Desk.tr("Close")
            onClicked: Qt.quit()
        }
    }
}
