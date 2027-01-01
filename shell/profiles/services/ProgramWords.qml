// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the spelling of timelang.qml, whose way this goes; the work is Flatpak's (modules/flatpak_words.py)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.pieces
import qs.services
import qs.utils

Scope {
    id: root

    property var missing: ({ languages: [], bytes: 0 })
    property string trouble: ""
    property bool comesByItself: false
    readonly property bool loading: helper.running === "load"
    readonly property bool shown: root.missing.languages.length > 0

    readonly property string names: root.missing.languages.map(l => Qt.locale(l).nativeLanguageName || l).join(", ")
    readonly property string size: Size.wordsOrNone(root.missing.bytes)
    readonly property string title: Tr.tr("Programs from Flathub: %1").arg(root.names)
    readonly property string text: [root.stateText, root.size !== "" ? Tr.tr("About %1 on the disk.").arg(root.size) : ""].filter(Boolean).join(" ")
    readonly property string stateText: root.loading ? Tr.tr("Loading the words, as far as the programs have them...") : root.trouble !== "" ? root.trouble : Nmcli.metered ? Tr.tr("This network counts what it loads, so the words wait.") : Tr.tr("The words of this language are not here yet. Not every program has them.")
    readonly property string verb: Nmcli.metered ? Tr.tr("Load now anyway") : Tr.tr("Load")

    function explain(error: string): string {
        return ({
                offline: Tr.tr("There is no connection."),
                space: Tr.tr("There is not enough room on the disk.")
            })[error] ?? error;
    }

    function follow(): void {
        root.comesByItself = true;
        root.look();
    }

    function look(): void {
        helper.call(["look"], said => {
            if (!said.ok)
                return;
            root.missing = said;
            if (root.comesByItself && root.shown && !Nmcli.metered)
                root.load();
        }, null);
    }

    function load(): void {
        root.comesByItself = false;
        root.trouble = "";
        helper.call(["load"], said => {
            root.trouble = said.ok ? "" : root.explain(said.error);
            root.look();
        }, null);
    }

    HelperProcess {
        id: helper

        script: `file://${Paths.modules}/flatpak_words.py`
    }
}
