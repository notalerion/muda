//@ pragma UseQApplication
//@ pragma AppId muda-system
//@ pragma ShellId muda-system
// SPDX-License-Identifier: GPL-3.0-or-later
// System Properties, the small classic window behind "Advanced system settings".
// Opens at a tab with app:name, app:hardware, app:advanced or app:remote (see open).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "kit"
import "properties"

ShellRoot {
    Sheet {
        id: window

        property var kept: ({ host: "", about: "" })
        property string host: ""
        property string about: ""
        property bool renaming: false
        readonly property bool hostGood: /^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$/.test(host)
        readonly property var jobs: [
            { text: host, was: kept.host, good: renaming && hostGood, option: "--static" },
            { text: about, was: kept.about, good: true, option: "--pretty" }
        ].filter(j => j.good && j.text !== j.was).map(j => ["hostnamectl", "set-hostname", j.option, "--", j.text])

        implicitWidth: 412
        implicitHeight: 466
        name: tr("System Properties")
        dirty: jobs.length > 0
        busy: writer.running
        tab: String(JSON.parse(Quickshell.env("MUDA_TWIN_FILES") || "[]")[0] ?? "").replace("app:", "")
        tabs: [
            { id: "name", text: tr("Computer Name"), page: "ComputerName.qml" },
            { id: "hardware", text: tr("Hardware"), page: "Groups.qml", given: { groups: [
                { name: tr("Device Manager"), about: tr("The Device Manager lists all the hardware devices installed on your computer, with their drivers."), button: tr("Device Manager"), settings: "device-manager" },
                { name: tr("Printers"), about: tr("Add printers, choose the default one and see what waits to be printed."), button: tr("Printers & scanners"), settings: "printers" }
            ] } },
            { id: "advanced", text: tr("Advanced"), page: "Groups.qml", given: { groups: [
                { name: tr("Performance"), about: tr("Visual effects: animations and transparency"), button: tr("Settings..."), settings: "accessibility" },
                { name: tr("User Profiles"), about: tr("Your account, its picture and how you sign in"), button: tr("Settings..."), settings: "accounts" },
                { name: tr("Startup"), about: tr("Apps that start when you sign in"), button: tr("Settings..."), settings: "startup" }
            ] } },
            { id: "remote", text: tr("Remote"), page: "Groups.qml", given: { groups: [
                { name: tr("Shared desk"), about: tr("Use one mouse and keyboard, the clipboard and files across your computers."), button: tr("Settings..."), settings: "shared-desk" }
            ] } }
        ]
        onWrite: writer.next(jobs)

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
                    window.kept = { host: got.StaticHostname || got.Hostname || kernelName.text().trim(), about: got.PrettyHostname || "" };
                    window.host = window.kept.host;
                    window.about = window.kept.about;
                    window.renaming = false;
                }
            }
        }

        FileView {
            id: kernelName

            path: "/proc/sys/kernel/hostname"
            blockLoading: true
        }

        // hostnamectl asks for the password itself
        Process {
            id: writer

            property var left: []

            function next(jobs: var): void {
                if (jobs.length) {
                    left = jobs.slice(1);
                    command = jobs[0];
                    running = true;
                } else if (window.closing) {
                    Qt.quit();
                } else {
                    reader.running = true;
                }
            }

            onExited: code => { // qmllint disable signal-handler-parameters
                if (code === 0)
                    Qt.callLater(next, left);
                else
                    window.tell(window.name, window.tr("The name was not changed."));
            }
        }
    }
}
