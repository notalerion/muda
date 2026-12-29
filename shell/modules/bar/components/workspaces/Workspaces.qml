pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Caelestia
import Caelestia.Components
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.services
import qs.utils

ClipRect {
    id: root

    required property ShellScreen screen
    required property bool fullscreen

    readonly property HyprlandMonitor monitor: Hypr.monitorFor(screen)
    readonly property bool onSpecial: !!Hypr.specialWorkspaceFor(monitor)
    readonly property string activeWsAddress: monitor?.activeWorkspace?.address ?? ""
    readonly property int activeWsIdx: activeWsAddress ? workspaceIndex(activeWsAddress) : -1
    readonly property int shown: Math.max(1, Config.bar.workspaces.shown)

    readonly property var desktopIds: Hypr.desktopsOn(monitor?.name ?? "").map(d => d.id)

    readonly property var wsAddresses: {
        if (Config.bar.workspaces.showUnoccupied)
            return Array.from({
                length: shown
            }, (_, i) => String(i + 1));

        const allMonitors = !Config.bar.workspaces.perMonitor;
        const ignoredTags = GlobalConfig.bar.workspaces.ignoredTags;
        const workspaces = Hypr.workspaces.values.filter(w => Number.isInteger(Number(w.address)) && (allMonitors || w.monitor === root.monitor) && (w.address === activeWsAddress || w.toplevels.values.some(t => !Hypr.isToplevelIgnored(t, ignoredTags))));
        const currentIdx = workspaces.findIndex(w => w.address === activeWsAddress);
        if (currentIdx < 0)
            return [];

        const end = CUtils.clamp(currentIdx + 1, Math.min(shown, workspaces.length), workspaces.length);
        const start = Math.max(0, end - shown);

        return workspaces.slice(start, end).map(w => w.address);
    }

    readonly property var workspaces: {
        CUtils.dependency(workspaces.itemsDirty);
        return wsAddresses.map(ws => workspaces.itemAtIndex(workspaceIndex(ws)));
    }

    // Only relevant for when showUnoccupied is true
    readonly property int groupOffset: {
        if (!Config.bar.workspaces.showUnoccupied)
            return 0;
        return Math.floor((Math.max(1, Hypr.desktopNumber(activeWsAddress)) - 1) / shown) * shown;
    }

    readonly property list<HyprlandToplevel> minimizedWindows: Hypr.minimizedToplevels(GlobalConfig.bar.workspaces.ignoredTags)
    readonly property bool hasMinimized: minimizedWindows.length > 0

    property real blur: onSpecial ? 1 : 0

    function workspaceIndex(ws: string): int {
        if (!Config.bar.workspaces.showUnoccupied)
            return wsAddresses.indexOf(ws);

        const number = Hypr.desktopNumber(ws);
        if (number < 1)
            return -1;

        let index = number - 1;
        while (index < 0)
            index += shown;
        return index % shown;
    }

    implicitWidth: Tokens.sizes.bar.innerWidth
    implicitHeight: workspaces.layoutHeight + (minimized.item ? minimized.item.implicitHeight + Tokens.spacing.extraSmall : 0) + workspaces.anchors.margins * 2

    color: Colours.tPalette.surfaceContainer
    radius: Tokens.rounding.full

    Item {
        anchors.fill: parent
        scale: root.onSpecial ? 0.8 : 1
        opacity: root.onSpecial ? 0.5 : 1
        visible: !root.fullscreen

        layer.enabled: root.blur > 0
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: root.blur
            blurMax: 32
        }

        Loader {
            asynchronous: true
            opacity: Config.bar.workspaces.occupiedBg ? 1 : 0
            active: opacity > 0

            anchors.fill: parent
            anchors.margins: Tokens.padding.extraSmall

            sourceComponent: OccupiedBg {
                workspaces: root.workspaces
                wsSpacing: workspaces.spacing
            }

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }

        LazyListView {
            id: workspaces

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.padding.extraSmall
            implicitHeight: contentHeight

            spacing: Tokens.spacing.extraSmall
            removeDuration: Tokens.anim.durations.expressiveDefaultEffects

            model: ScriptModel {
                values: root.wsAddresses
            }

            delegate: Workspace {
                activeWsAddress: root.activeWsAddress
                ws: Config.bar.workspaces.showUnoccupied ? String(root.desktopIds[root.groupOffset + index] ?? "") : modelData
                number: Config.bar.workspaces.showUnoccupied ? root.groupOffset + index + 1 : Hypr.desktopNumber(modelData)
                monitor: root.monitor

                displayType: Config.bar.workspaces.displayType
                showWindows: Config.bar.workspaces.showWindows
                iconRules: GlobalConfig.bar.workspaces.workspaceIcons
                activeLabel: Config.bar.workspaces.activeLabel
                occupiedLabel: Config.bar.workspaces.occupiedLabel
                label: Config.bar.workspaces.label
            }
        }

        Loader {
            asynchronous: true
            opacity: Config.bar.workspaces.showUnoccupied ? 0 : 1
            active: opacity > 0

            anchors.fill: parent
            anchors.margins: Tokens.padding.extraSmall

            sourceComponent: GapMarkers {
                workspaces: root.workspaces
                wsSpacing: workspaces.spacing
            }

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }

        Loader {
            asynchronous: true
            anchors.left: workspaces.left
            anchors.right: workspaces.right
            active: Config.bar.workspaces.activeIndicator

            sourceComponent: ActiveIndicator {
                activeWs: {
                    CUtils.dependency(workspaces.itemsDirty);
                    return workspaces.itemAtIndex(root.activeWsIdx) as Workspace;
                }
                mask: workspaces
            }
        }

        MouseArea {
            anchors.fill: workspaces
            onClicked: event => {
                const wsItem = workspaces.itemAt(event.x, event.y) as Workspace;
                if (!wsItem)
                    return;

                const pos = mapToItem(wsItem, event.x, event.y);
                const win = wsItem.windowAt(pos.x, pos.y);
                if (win) {
                    if (Hypr.isMinimized(win))
                        Hypr.restoreWindow(win.address);
                    else
                        Hypr.focusWindow(win.address);
                    return;
                }

                const ws = wsItem.ws;
                if (!ws)
                    Hypr.desktopCall("focus", wsItem.number, root.monitor?.name ?? "");
                else if (Hypr.focusedWorkspace?.address !== ws)
                    Hypr.desktopCall("focus_id", Number(ws), root.monitor?.name ?? "");
                else
                    Hypr.toggleSpecial("special", root.monitor?.name ?? "");
            }
        }

        Loader {
            id: minimized

            anchors.left: workspaces.left
            anchors.right: workspaces.right
            anchors.top: workspaces.bottom
            anchors.topMargin: Tokens.spacing.extraSmall

            active: root.hasMinimized
            visible: active

            sourceComponent: Column {
                id: minCol

                spacing: Tokens.spacing.extraSmall

                StyledRect {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width - Tokens.padding.extraSmall * 2
                    height: 1
                    color: Colours.palette.outlineVariant
                }

                Column {
                    width: minCol.width
                    spacing: 0

                    Repeater {
                        model: ScriptModel {
                            values: root.minimizedWindows
                        }

                        delegate: MaterialIcon {
                            id: minIcon

                            required property HyprlandToplevel modelData

                            width: minCol.width
                            grade: 0
                            horizontalAlignment: Text.AlignHCenter
                            text: Icons.getAppCategoryIcon(modelData.lastIpcObject.class, "terminal")
                            color: Colours.palette.outline

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Hypr.restoreWindow(minIcon.modelData.address)
                            }
                        }
                    }
                }
            }
        }

        Behavior on scale {
            Anim {}
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    Loader {
        id: specialWs

        anchors.fill: parent

        asynchronous: true
        active: opacity > 0
        opacity: root.onSpecial ? 1 : 0

        sourceComponent: Item {
            StyledRect {
                anchors.fill: parent
                radius: Tokens.rounding.full
                color: Qt.alpha("black", Colours.mode === ColoursImpl.Light ? 0 : 0.2)
            }

            SpecialWorkspaces {
                anchors.fill: parent
                anchors.margins: Tokens.padding.extraSmall
                monitor: root.monitor

                scale: 0.5
                Component.onCompleted: scale = Qt.binding(() => root.onSpecial ? 1 : 0.5)

                Behavior on scale {
                    Anim {}
                }
            }
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    Behavior on blur {
        Anim {
            type: Anim.StandardSmall
        }
    }

    Behavior on implicitHeight {
        Anim {}
    }
}
