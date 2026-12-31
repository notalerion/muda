// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/taskView, where each style had its own
// A desktop in the task view, without a look. The one after the last is the new one.
import QtQuick

QtObject {
    id: root

    required property OverviewContent view
    required property int index

    readonly property var desktop: root.view.desktops[root.index] ?? null
    readonly property bool newWorkspace: root.index >= root.view.desktops.length
    readonly property int workspace: root.desktop?.id ?? 0
    readonly property int number: root.desktop?.number ?? 0
    readonly property string name: root.desktop?.name ?? ""
    readonly property string screenLabel: root.view.overview.allScreens && !root.newWorkspace ? root.desktop?.screen ?? "" : ""
    readonly property bool canClose: !root.newWorkspace && !root.view.overview.isLast(root.desktop, root.view.desktops)
    readonly property bool shown: root.view.overview.isShown(root.desktop)
    readonly property bool droppable: root.view.hoveredWorkspace === root
    readonly property var windows: root.newWorkspace ? [] : root.view.overview.windowsOn(root.workspace)

    function close(): void {
        root.view.services.wm.closeDesktop(root.workspace, root.desktop?.screen ?? root.view.screenName);
    }

    function rename(name: string): void {
        if (root.workspace > 0)
            root.view.services.wm.renameDesktop(root.workspace, name);
    }
}
