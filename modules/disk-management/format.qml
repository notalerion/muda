//@ pragma UseQApplication
//@ pragma AppId muda-format
//@ pragma ShellId muda-format
// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the Format window of Windows 11 and "Format Volume" of GNOME Disks; format.py does the work
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "kit"

ShellRoot {
    StickWindow {
        id: window

        readonly property string what: Quickshell.env("MUDA_FORMAT") || ""
        property string drive: ""
        property var stick: null
        property var kinds: []
        property string kind: "exfat"
        property bool everything: false
        property string path: ""
        readonly property bool working: ["close", "write", "erase", "stopping"].includes(window.step)
        readonly property var chosen: window.kinds.find(k => k.kind === window.kind) ?? null
        readonly property bool nothingToShow: window.stick === null && window.failed !== "" && !window.working
        readonly property bool ready: window.stick !== null && window.stick.refused === "" && window.chosen?.can === true && !window.working
        readonly property var words: ({
                exfat: [tr("For every computer"), tr("Windows, Mac, Linux, cameras and televisions of today. Files of any size (exFAT)")],
                ext4: [tr("For Linux"), tr("Keeps owners and rights of files. Windows and Mac cannot read it (ext4)")],
                vfat: [tr("For old devices"), tr("Car radios, old cameras and consoles. No file larger than 4 GB (FAT32)")]
            })
        heading: window.called(window.stick)
        counted: window.step === "erase"
        instead: window.nothingToShow ? window.failed : ""
        message: window.nothingToShow ? "" : window.failed || (window.steps[window.step] ?? "")
        steps: ({
                close: tr("Closing the drive..."),
                write: tr("Formatting..."),
                erase: tr("Writing over everything..."),
                stopping: tr("Stopping..."),
                done: tr("Done. The drive is empty and ready.")
            })

        function whyUnread(said: var): string {
            return said.gone ? said.error : window.tr("The disks cannot be read. This needs the service UDisks2 (package udisks2).");
        }

        function read(message: string): void {
            reader.call(["look", window.drive || window.what], said => {
                window.stick = said.ok ? said.stick : null;
                window.drive = said.stick?.drive ?? window.drive;
                window.kinds = said.kinds ?? window.kinds;
                window.failed = message || (said.ok ? said.stick.refused : window.whyUnread(said));
            });
        }

        function start(): void {
            if (!window.ready)
                return;
            const order = ["write", window.stick.id, window.stick.key, window.kind, label.text.trim(), window.everything ? "all" : "quick"];
            window.askToDelete(window.stick, window.tr("Delete and format"), () => window.write(order));
        }

        function write(order: var): void {
            window.path = "";
            window.begin("close");
            writer.call(order, window.ended, window.heard);
        }

        function whyNot(said: var): string {
            if (said.ok)
                return said.path ? "" : window.tr("It is formatted, but it did not open. Take it out and put it in again.");
            if (said.stopped)
                return window.tr("Stopped. What was on the drive is gone; format it again before you use it.");
            return window.whyOutOfReach(said) || said.error;
        }

        function ended(said: var): void {
            window.step = said.ok ? "done" : "";
            window.path = said.path ?? "";
            window.failed = window.whyNot(said);
            if (window.path)
                window.openFolder();
            if (said.gone)
                window.stick = null;
            else
                window.read(window.failed);
        }

        function stop(): void {
            window.step = "stopping";
            stopper.call(["stop", window.stick.id], said => {
                if (!said.ok)
                    window.failed = said.error;
            });
        }

        function openFolder(): void {
            Quickshell.execDetached([Quickshell.shellPath("../files/open"), window.path]);
        }

        name: tr("Format %1").arg(called(stick))
        implicitHeight: Math.min(680, (screen?.height ?? 1080) - 120)
        askClose: () => {
            if (window.step === "erase")
                window.askToStop(window.tr("Stop writing over the drive?"), window.tr("What was on it is gone already. Format it again before you use it."), window.stop);
            else if (!window.working)
                Qt.quit();
        }
        Component.onCompleted: read("")

        Helper {
            id: reader

            script: Qt.resolvedUrl("format.py")
        }

        Helper {
            id: writer

            script: Qt.resolvedUrl("format.py")
        }

        Helper {
            id: stopper

            script: Qt.resolvedUrl("format.py")
        }

        Words {
            width: parent.width
            visible: window.stick !== null
            ui: window
            size: 14
            color: window.dim
            text: window.stick ? [window.stick.name, Size.words(window.stick.size), window.stick.device].filter(Boolean).join(" · ") : ""
        }
        Words {
            topPadding: 8
            ui: window
            size: 14
            strong: true
            visible: window.stick !== null
            text: window.tr("On it now")
        }
        Repeater {
            model: window.stick?.volumes ?? []

            Words {
                required property var modelData

                width: window.rows.width
                ui: window
                size: 14
                wrapMode: Text.Wrap
                text: window.holds(modelData)
            }
        }
        Words {
            visible: window.stick !== null && window.stick.volumes.length === 0
            ui: window
            size: 14
            text: window.tr("Nothing")
        }
        Words {
            topPadding: 8
            ui: window
            size: 14
            strong: true
            text: window.tr("Name")
        }
        InputBox {
            id: label

            width: parent.width
            enabled: !window.working
            ui: window
            hint: window.tr("%1 characters at most").arg(window.chosen?.longest ?? 11)
            input.maximumLength: window.chosen?.longest ?? 11
            onAccepted: window.start()
        }
        Words {
            visible: window.kinds.length > 0
            topPadding: 8
            ui: window
            size: 14
            strong: true
            text: window.tr("What it is for")
        }
        Repeater {
            model: window.kinds

            Choice {
                required property var modelData

                width: window.rows.width
                enabled: modelData.can && !window.working
                ui: window
                round: true
                on: window.kind === modelData.kind
                text: window.words[modelData.kind][0]
                about: modelData.can ? window.words[modelData.kind][1] : window.tr("This computer cannot do it for this drive")
                onChosen: window.kind = modelData.kind
            }
        }
        Choice {
            width: parent.width
            enabled: !window.working
            ui: window
            on: window.everything
            text: window.tr("Write over everything")
            about: window.tr("Nobody can bring the old files back. Takes from some minutes to several hours; the time is shown once it runs, and it can be stopped. Without it the drive is ready in seconds")
            onChosen: window.everything = !window.everything
        }

        buttons: [
            Push {
                visible: window.step === "erase"
                ui: window
                text: window.tr("Stop")
                onClicked: window.stop()
            },
            Push {
                visible: !window.working && window.failed !== "" && !window.ready
                ui: window
                text: window.tr("Try again")
                onClicked: window.read("")
            },
            Push {
                visible: window.step === "done" && window.path !== ""
                ui: window
                first: true
                text: window.tr("Open")
                onClicked: window.openFolder()
            },
            Push {
                visible: !window.working && window.step !== "done" && !window.nothingToShow
                enabled: window.ready
                ui: window
                first: true
                text: window.tr("Start")
                onClicked: window.start()
            },
            Push {
                visible: !window.working
                ui: window
                text: window.tr("Close")
                onClicked: Qt.quit()
            }
        ]
    }
}
