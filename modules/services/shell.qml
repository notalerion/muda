//@ pragma UseQApplication
//@ pragma AppId muda-services
//@ pragma ShellId muda-services
// SPDX-License-Identifier: GPL-3.0-or-later
// Services and open ports. A program of its own: it works when the shell hangs, and closing its window
// ends all of it. Started by ./open. Each style draws its own window in <style>/Face.qml.
import QtQuick
import Quickshell
import Quickshell.Io
import "kit"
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

    Services {
        id: engine

        awake: window.visible && !window.minimized
    }

    Frame {
        id: window

        fullscreen: face.item?.whole ?? false

        name: engine.tr("Services")
        iconName: "preferences-system-services"
        // The face draws its own, or the compositor does
        titleShown: false
        base: look.base
        implicitWidth: Math.min(1080, (screen?.width ?? 1920) - 80)
        implicitHeight: Math.min(720, (screen?.height ?? 1080) - 120)
        minimumSize: Qt.size(420, 360)

        Look {
            id: look

            style: root.style || "default"
            frame: window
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
        target: "services"

        // Opens a page, a service (its id or unit) or a port (its id or number)
        function visit(what: string): void {
            if (what === "services" || what === "ports")
                engine.page = what;
            else if (what)
                engine.goTo(what);
        }
    }

    Component.onCompleted: {
        const what = Quickshell.env("MUDA_SERVICES_SHOW");
        if (what === "ports" || what === "services")
            engine.page = what;
        else if (what)
            engine.goTo(what);
    }
}
