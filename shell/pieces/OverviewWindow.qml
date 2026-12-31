// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/taskView, where each style had its own
// A window in the task view, without a look: what it is and what one can do with it.
import QtQuick

QtObject {
    id: root

    required property var services
    required property var window

    readonly property string address: String(root.window?.address ?? "")
    readonly property string title: String(root.window?.title ?? "")
    readonly property string appId: String(root.window?.appId ?? "")
    readonly property bool minimized: Boolean(root.window?.isMinimized)
    readonly property bool pinned: Boolean(root.window?.pinned)
    readonly property bool programPinned: Boolean(root.services.wm.isProgramPinned(root.appId))

    function close(): void {
        root.tell("closeWindow");
    }

    function pin(): void {
        root.tell("pinWindow");
    }

    function pinProgram(): void {
        root.tell("pinProgram");
    }

    function minimizeOrRestore(): void {
        root.tell(root.minimized ? "restoreWindow" : "minimizeWindow");
    }

    function tell(what: string): void {
        if (root.address !== "")
            root.services.wm[what](root.address);
    }
}
