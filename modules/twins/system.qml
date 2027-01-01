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
        readonly property bool hostWrong: renaming && !hostGood
        readonly property var jobs: [
            { text: host, was: kept.host, good: renaming && hostGood, option: "--static" },
            { text: about, was: kept.about, good: true, option: "--pretty" }
        ].filter(j => j.good && j.text !== j.was).map(j => ["set-hostname", j.option, "--", j.text])

        implicitWidth: 412
        implicitHeight: 466
        name: tr("System Properties")
        dirty: jobs.length > 0 || hostWrong
        busy: writer.busy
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
        onWrite: {
            if (hostWrong)
                tell(name, tr("A computer name has letters, digits and hyphens, without a hyphen at its beginning or end."));
            else
                put(jobs);
        }
        Component.onCompleted: read()

        function read(): void {
            reader.call(["--json=short"], said => {
                kept = { host: said.StaticHostname || said.Hostname || kernelName.text().trim(), about: said.PrettyHostname || "" };
                host = kept.host;
                about = kept.about;
                renaming = false;
            });
        }

        function put(jobs: var): void {
            const [job, ...later] = jobs;
            if (job)
                writer.call(job, said => said.ok ? put(later) : tell(name, tr("The name was not changed.")));
            else if (closing)
                Qt.quit();
            else
                read();
        }

        Helper {
            id: reader

            script: "hostnamectl"
        }

        FileView {
            id: kernelName

            path: "/proc/sys/kernel/hostname"
            blockLoading: true
        }

        // hostnamectl asks for the password itself
        Helper {
            id: writer

            script: "hostnamectl"
            text: true
        }
    }
}
