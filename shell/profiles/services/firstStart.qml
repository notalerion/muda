// SPDX-License-Identifier: GPL-3.0-or-later
// The first start (shell/modules/firststart). It only keeps where the user is and which programs
// are wanted: each question is answered through the service of its own settings page, at once.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.utils

Scope {
    id: root

    property bool open: false
    readonly property bool read: kept.settled
    // { version, wanted, done, step, answered }. wanted: by `muda install` on a new computer, or by the image.
    // answered: the pages the installer has asked already, by id; they are left out this one time
    readonly property alias stored: kept.stored

    readonly property string folder: `${Paths.modules}/first-start`

    // [{ id, name, icon, programs: [{ package, name, about, installed, coming }] }]
    property var groups: []
    property bool asked: false
    property var chosen: []
    property bool installing: false
    property string progress: ""
    property string error: ""
    property bool installed: false
    readonly property string programsText: root.error || (root.installing ? root.progress || Tr.tr("Installing...") : root.installed ? Tr.tr("Installed") : "")

    function show(): void {
        root.open = true;
    }

    function save(part: var): void {
        kept.change(part);
    }

    // Closed on the way: it does not come back by itself, and opened again it goes on where it was
    function close(): void {
        root.open = false;
        root.save({ wanted: false, done: true });
    }

    function finish(): void {
        root.open = false;
        root.save({ wanted: false, done: true, step: "", answered: undefined });
    }

    function loadPrograms(): void {
        if (root.asked)
            return;
        root.asked = true;
        root.list();
    }

    // Nothing is marked before the person marks it
    function list(): void {
        programs.call(["list"], said => root.groups = said.groups ?? root.groups, null);
    }

    function choose(name: string, on: bool): void {
        root.installed = false;
        root.chosen = on ? [...root.chosen.filter(p => p !== name), name] : root.chosen.filter(p => p !== name);
    }

    function install(): void {
        if (root.installing || root.chosen.length === 0)
            return;
        root.error = root.progress = "";
        root.installing = true;
        programs.call(["install", ...root.chosen], said => {
            root.installing = false;
            root.installed = said.ok === true;
            root.error = root.installed ? "" : Tr.tr(said.error || "The programs could not be installed");
            if (root.installed)
                root.chosen = [];
            else if (!root.open)
                notices.tell(Tr.tr("The programs could not be installed"), root.error, "dialog-error");
            root.list();
        }, said => root.progress = said.line || root.progress);
    }

    Notices {
        id: notices

        app: Tr.tr("Programs")
    }

    HelperProcess {
        id: programs

        script: `file://${root.folder}/programs.py`
    }

    Kept {
        id: kept

        name: "first-start"
        onRead: values => {
            if (!kept.settled && values.wanted === true)
                root.open = true;
        }
    }

    IpcHandler {
        target: "firstStart"

        function open(): void {
            root.show();
        }
    }
}
