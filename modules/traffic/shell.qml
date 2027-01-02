//@ pragma UseQApplication
//@ pragma AppId muda-traffic
//@ pragma ShellId muda-traffic
import QtQuick
import Quickshell
import Quickshell.Io
import "kit"
import "default" as Default
import "windows" as Windows
import "nothing" as Nothing

ShellRoot {
    id: root

    settings.watchFiles: false

    Traffic {
        id: engine

        awake: window.visible && !window.minimized
    }

    FaceWindow {
        id: window

        model: engine
        faceOf: style => Qt.resolvedUrl(`${style}/Face.qml`)
        name: engine.tr("Network Traffic")
        appId: "muda-traffic"
        iconName: "preferences-system-network"
        titleShown: false
        room: Qt.size(1120, 720)
        minimumSize: Qt.size(520, 400)
    }

    IpcHandler {
        target: "traffic"

        function visit(what: string): void {
            engine.visitArg(what);
        }
    }

    Component.onCompleted: {
        const what = Quickshell.env("MUDA_TRAFFIC_SHOW");
        if (what)
            engine.visitArg(what);
    }
}
