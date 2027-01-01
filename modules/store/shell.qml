//@ pragma UseQApplication
//@ pragma AppId muda-store
//@ pragma ShellId muda-store
// SPDX-License-Identifier: GPL-3.0-or-later
// Muda Store. A program of its own, started by ./open; closing its window ends all of it. Each style draws its own window in <style>/Face.qml.
import QtCore
import QtQuick
import Quickshell
import Quickshell.Io
import "kit"
import "kit" as Kit
// Not used by name: Quickshell only knows the files of folders it finds in an import
import "default" as Default
import "windows" as Windows
import "nothing" as Nothing

ShellRoot {
    id: root

    settings.watchFiles: false          // an update of ours must not load it anew under the hands

    Store {
        id: engine

        files: ({ pick: what => {
                filesLoader.active = true;
                const dialog = filesLoader.item as Kit.Files;
                const folder = StandardPaths.writableLocation(StandardPaths.DocumentsLocation);
                dialog.pick(Object.assign({ folder: dialog.plain(folder) }, what));
            } })
    }

    FaceWindow {
        id: window

        model: engine
        faceOf: style => Qt.resolvedUrl(`${style}/Face.qml`)
        name: engine.tr("Store")
        appId: "muda-store"
        iconName: "muda-store"
        askClose: () => engine.askClose()
        // The other styles have the title bar of the compositor, or none
        titleShown: window.wears.ownTitle
        room: Qt.size(1200, 800)

        Item {
            readonly property bool inFront: Window.active

            onInFrontChanged: if (inFront) engine.lookAround()
        }

        // Inside the window: without one it belongs to, the dialog does not open. Loaded when it is needed
        Loader {
            id: filesLoader

            active: false
            source: "kit/Files.qml"
        }
    }

    IpcHandler {
        target: "store"

        // What ./open takes: a page, search:WORDS, remove:ENTRY, copy:SOURCE:ID:KEY or the id of a program
        function visit(what: string): void {
            root.show(what);
        }
    }

    function show(what: string): void {
        if (["home", "library", "downloads", "mine"].includes(what))
            engine.visit(what, "");
        else if (what.startsWith("search:"))
            engine.search(what.slice(7));
        else if (what.startsWith("remove:"))
            engine.uninstall(what.slice(7));
        else if (what.startsWith("copy:"))
            engine.removeCopy(what.split(":")[1], what.split(":")[2], what.split(":").slice(3).join(":"));
        else if (what)
            engine.visit("app", what);
    }

    Component.onCompleted: root.show(Quickshell.env("MUDA_STORE_SHOW") ?? "")
}
