// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/tasks/Tasks.qml), GPL-3.0.
// The app buttons. Each has a computed place, so they slide when one comes, goes or is dragged.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.pieces
import "../../../styles/windows"
import "tasks.js" as Buttons

MouseArea {
    id: root

    required property var bar
    property bool mainBar: true
    property real maxAvailableWidth: 600
    readonly property bool busy: previewPopup.visible || root.dragKey !== "" || root.draggedButton !== null

    signal appClicked()

    readonly property var services: root.bar.services
    readonly property string screenName: root.bar.screenName
    readonly property bool barAtBottom: root.bar.barAtBottom
    readonly property var options: root.services.taskbar
    readonly property int gap: root.options.get("spacing")
    readonly property string combine: root.options.get(root.mainBar ? "combine" : "combineOther")
    readonly property var sizes: ({ cell: root.bar.cell, wide: 160, gap: root.gap })

    readonly property var groups: root.options.buttonsOn(root.screenName, root.mainBar)
    readonly property var single: root.combine === "always" ? [] : root.options.windowButtonsOn(root.screenName, root.groups)
    readonly property bool labels: root.combine === "never" || (root.combine === "full" && root.single.length * root.sizes.wide <= root.maxAvailableWidth)
    readonly property var buttons: root.labels ? root.single : root.groups
    readonly property var byKey: root.buttons.reduce((all, b) => {
        all[b.key] = b;
        return all;
    }, {})
    readonly property var inOrder: root.dragOrder.length === 0 ? root.buttons
        : [...root.dragOrder.map(k => root.byKey[k]).filter(Boolean), ...root.buttons.filter(b => !root.dragOrder.includes(b.key))]
    readonly property var places: Buttons.arrange(root.inOrder, root.maxAvailableWidth, root.sizes)

    property string dragKey: ""
    property real dragX: 0
    property var dragOrder: []
    property bool settled: false
    property Item draggedButton: null

    function carry(key: string, x: real): void {
        const own = root.places.shown.find(b => b.key === key);
        if (!own)
            return;
        root.dragKey = key;
        root.dragX = Math.max(0, Math.min(x, Buttons.widthOf(root.places.shown, root.sizes) - Buttons.widthOf([own], root.sizes)));
        root.dragOrder = Buttons.carried(root.places.shown, root.places.hidden, own, root.dragX, root.sizes);
    }

    function drop(): void {
        root.options.orderButtons([...root.places.shown, ...root.places.hidden].map(b => b.group));
        root.dragKey = "";
        root.dragOrder = [];
    }

    Layout.fillHeight: true
    implicitWidth: Buttons.widthOf(root.places.shown, root.sizes) + (root.places.hidden.length > 0 ? root.gap + root.sizes.cell : 0)
    hoverEnabled: true
    acceptedButtons: Qt.NoButton

    Behavior on implicitWidth {
        enabled: root.settled
        Move {
            ms: 170
            curve: Motion.even
        }
    }

    // The first buttons are simply there; later ones come in
    Timer {
        running: true
        interval: 1500
        onTriggered: root.settled = true
    }

    ButtonPlaces {
        wm: root.services.wm
        screenName: root.screenName
        origin: Qt.point(0, root.barAtBottom ? (root.QsWindow.window?.screen?.height ?? 0) - (root.QsWindow.window?.height ?? 0) : 0)
        movedBy: [root.groups, root.places, root.x, root.width]
        buttons: () => root.places.shown.map((b, i) => ({ item: taskButtons.itemAt(i), windows: b.windows }))
    }

    readonly property alias keys: keyRow

    KeyRow {
        id: keyRow

        rowHeight: root.height
        buttons: () => root.places.shown.map((b, i) => taskButtons.itemAt(i)).filter(Boolean)
    }

    Repeater {
        id: taskButtons

        model: ScriptModel { values: root.places.shown.map(b => b.key) }

        TaskAppButton {
            id: taskBtn

            required property string modelData
            readonly property bool held: root.dragKey === taskBtn.modelData
            property bool placed: false

            height: root.height
            x: taskBtn.held ? root.dragX : (root.places.places[taskBtn.modelData] ?? 0)
            z: taskBtn.held ? 1 : 0
            appEntry: root.byKey[taskBtn.modelData] ?? null
            bar: root.bar
            draggable: !root.options.get("locked")

            onDragMoved: (x, y) => {
                previewPopup.close();
                root.carry(taskBtn.modelData, x - taskBtn.grabX);
            }
            onDropped: root.drop()
            onClicked: root.appClicked()
            onHoverPreviewRequested: previewPopup.show(taskBtn.appEntry, taskBtn)
            onDraggedChanged: {
                if (taskBtn.dragged) {
                    root.draggedButton = taskBtn;
                    if (previewPopup.anchorItem !== taskBtn)
                        previewPopup.close();
                } else if (root.draggedButton === taskBtn)
                    root.draggedButton = null;
            }
            onHoverPreviewDismissed: previewPopup.close()
            // Once a preview is open, the next app shows its own at once
            onHoveredChanged: {
                if (!taskBtn.hovered || !previewPopup.visible)
                    return;
                if (taskBtn.hasWindows)
                    previewPopup.show(taskBtn.appEntry, taskBtn);
                else
                    previewPopup.close();
            }

            Component.onCompleted: {
                if (root.settled)
                    comeIn.start();
                Qt.callLater(() => taskBtn.placed = true);
            }

            NumberAnimation {
                id: comeIn

                target: taskBtn
                properties: "opacity,scale"
                from: 0
                to: 1
                duration: Motion.fading(200)
                easing.type: Easing.OutCubic
            }

            Behavior on x {
                enabled: taskBtn.placed && !taskBtn.held
                Move {
                    curve: Motion.enter
                }
            }
        }
    }

    AppButton {
        id: moreButton

        bar: root.bar
        visible: root.places.hidden.length > 0
        x: Buttons.widthOf(root.places.shown, root.sizes) + root.gap
        height: root.height
        iconName: ""
        checked: morePopup.active
        press: () => morePopup.toggle()
        tip: root.services.i18n.tr("Show more apps")

        FluentIcon {
            anchors.centerIn: parent
            implicitSize: 16
            genuine: true
            icon: "more"
            color: moreButton.fg
        }

        BarPopup {
            id: morePopup

            anchorItem: moreButton
            barAtBottom: root.barAtBottom

            contentItem: Grid {
                anchors.centerIn: parent
                columns: Math.min(root.labels ? 1 : 5, Math.max(1, root.places.hidden.length))

                Repeater {
                    model: ScriptModel { values: morePopup.active ? root.places.hidden.map(b => b.key) : [] }

                    TaskAppButton {
                        id: hiddenBtn

                        required property string modelData

                        height: 48
                        nested: true
                        appEntry: root.byKey[hiddenBtn.modelData] ?? null
                        bar: root.bar
                        onClicked: {
                            root.appClicked();
                            // More windows than one: their previews open over the button of the flyout
                            if (hiddenBtn.windowCount < 2)
                                morePopup.close();
                        }
                        onHoverPreviewRequested: previewPopup.show(hiddenBtn.appEntry, moreButton)
                        onHoverPreviewDismissed: previewPopup.close()
                    }
                }
            }
        }
    }

    TaskPreview {
        id: previewPopup

        services: root.services
        barAtBottom: root.barAtBottom
        tasksHovered: root.containsMouse || root.draggedButton !== null
        allTaskEntries: previewPopup.visible ? root.groups : []
    }
}
