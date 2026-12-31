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
    readonly property string style: look.face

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

            frame: window
        }

        Loader {
            id: face

            anchors.fill: parent
            focus: true

            function show(): void {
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
