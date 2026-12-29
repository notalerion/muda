// SPDX-License-Identifier: GPL-3.0-or-later
// The open and save dialogs of the desktop: portal or the Qt theme's own
import QtQuick
import QtQuick.Dialogs

FileDialog {
    id: root

    property var done: null

    function plain(url: url): string {
        return decodeURIComponent(url.toString().replace(/^file:\/\//, ""));
    }

    function pick(what: var): void {
        root.title = what.title;
        root.fileMode = what.save ? FileDialog.SaveFile : what.many ? FileDialog.OpenFiles : FileDialog.OpenFile;
        root.nameFilters = what.filters ?? [];
        if (what.folder)
            root.currentFolder = `file://${encodeURI(what.folder)}`;
        root.done = what.done;
        root.open();
    }

    onAccepted: root.done?.(root.selectedFiles.map(f => root.plain(f)))
}
