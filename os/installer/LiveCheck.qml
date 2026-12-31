import QtQuick
import Quickshell
import Quickshell.Io
import "ui"

Check {
    id: root

    readonly property string tool: Qt.resolvedUrl("../../modules/diagnostics/computer.py").toString().replace("file://", "")

    component Tool: Process {
        id: tool

        property var then: null

        function start(args: var, then: var): void {
            if (running)
                return;
            tool.command = ["python3", "-B", root.tool, ...args];
            tool.then = then;
            tool.running = true;
        }

        stdout: StdioCollector {
            id: out
        }
        onExited: {
            let told;
            try {
                told = JSON.parse(out.text);
            } catch (e) {
                told = { ok: false, error: "The check does not answer. Try it again" };
            }
            tool.then(told);
        }
    }

    Tool { id: list }
    Tool { id: usb }
    Tool { id: deed }

    function did(args: var, then: var): void {
        root.busy = true;
        deed.start(args, told => {
            root.busy = false;
            then(told);
        });
    }

    Component.onCompleted: {
        T.lang = (Quickshell.env("MUDA_LANG") || Qt.locale().name).match(/^(es|pt|de)/)?.[1] ?? "en";
        root.look();
    }
    onLook: {
        root.told = null;
        list.start(["keep"], told => root.told = told);
    }
    onFindSticks: usb.start(["sticks"], told => root.sticks = told.sticks ?? [])
    onSound: root.did(["sound"], told => root.played(told))
    onHeard: yes => root.did(["heard", yes ? "yes" : "no"], told => root.told = told)
    onSave: where => root.did(["save", where], told => root.said = told.ok ? T.tr("Saved: %1", told.path) : T.tr(told.error))
    onSend: root.did(["send"], told => root.said = told.ok ? T.tr("Sent. Its number is %1", told.id) : T.tr("It was not sent: %1", T.tr(told.error)))
    onLeave: Qt.quit()
}
