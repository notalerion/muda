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
    property string style: ""

    // hypr/hyprland/profiles.lua keeps the style in use here
    function readState(): void {
        let state = {};
        try {
            state = JSON.parse(stateFile.text());
        } catch (e) {}
        const styles = ["windows", "nothing"];
        // A style of the user's own looks like the one it is made from
        root.style = styles.find(s => s === state.name) ?? styles.find(s => s === state.fallback) ?? "default";
    }

    FileView {
        id: stateFile

        path: Quickshell.env("MUDA_HYPR_PROFILE_STATE") || `${Quickshell.env("XDG_RUNTIME_DIR")}/hypr/${Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")}/muda-profile.json`
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.readState()
        onLoadFailed: root.readState()
    }

    Store {
        id: engine

        files: ({ pick: what => {
                filesLoader.active = true;
                const dialog = filesLoader.item as Kit.Files;
                const folder = StandardPaths.writableLocation(StandardPaths.DocumentsLocation);
                dialog.pick(Object.assign({ folder: dialog.plain(folder) }, what));
            } })
    }

    Frame {
        id: window

        fullscreen: face.item?.whole ?? false

        name: engine.tr("Store")
        iconName: "muda-store"
        askClose: () => engine.askClose()
        // The other styles have the title bar of the compositor, or none
        titleShown: root.style === "windows"
        base: look.base
        implicitWidth: Math.min(1200, (screen?.width ?? 1920) - 80)
        implicitHeight: Math.min(800, (screen?.height ?? 1080) - 120)
        minimumSize: Qt.size(420, 360)

        Look {
            id: look

            style: root.style || "default"
            frame: window
        }

        // Inside the window: without one it belongs to, the dialog does not open. Loaded when it is needed
        Loader {
            id: filesLoader

            active: false
            source: "kit/Files.qml"
        }

        Loader {
            id: face

            anchors.fill: parent
            focus: true

            function show(): void {
                if (root.style)
                    face.setSource(`${root.style}/Face.qml`, { model: engine, look: look });
            }

            Component.onCompleted: show()
            onLoaded: (item as Item).forceActiveFocus()

            Connections {
                target: root

                function onStyleChanged(): void {
                    face.show();
                }
            }
        }
    }

    IpcHandler {
        target: "store"

        // What ./open takes: a page, search:WORDS or the id of a program
        function visit(what: string): void {
            root.show(what);
        }
    }

    function show(what: string): void {
        if (["home", "library", "downloads", "mine"].includes(what))
            engine.visit(what, "");
        else if (what.startsWith("search:"))
            engine.search(what.slice(7));
        else if (what)
            engine.visit("app", what);
    }

    Component.onCompleted: root.show(Quickshell.env("MUDA_STORE_SHOW") ?? "")
}
