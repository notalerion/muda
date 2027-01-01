pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.look
import qs.modules.nexus
import qs.modules.bar.components
import qs.modules.bar.popouts as BarPopouts
import qs.modules.bar.components.workspaces

ColumnLayout {
    id: root

    required property ShellScreen screen
    required property ScreenState screenState
    required property BarPopouts.Wrapper popouts
    required property bool fullscreen
    readonly property int vPadding: Tokens.padding.large
    readonly property var programsEntry: ({ id: "programs", enabled: true })

    function closeTray(): void {
        if (!Config.bar.tray.compact)
            return;

        for (let i = 0; i < repeater.count; i++) {
            const tray = (repeater.itemAt(i) as EntryWrapper)?.item as Tray;
            if (tray)
                tray.expanded = false;
        }
    }

    function checkPopout(y: real): void {
        const ch = childAt(width / 2, y) as EntryWrapper;

        if (ch?.entryId !== "tray")
            closeTray();

        if (!ch) {
            popouts.hasCurrent = false;
            return;
        }

        const id = ch.entryId;
        const top = ch.y;

        if (id === "statusIcons" && Config.bar.popouts.statusIcons) {
            const items = (ch.item as StatusIcons).items;
            const icon = items.childAt(items.width / 2, mapToItem(items, 0, y).y);
            if (icon?.name) {
                popouts.currentName = icon.name;
                popouts.currentCenter = Qt.binding(() => icon.mapToItem(root, 0, icon.implicitHeight / 2).y);
                popouts.hasCurrent = true;
            }
        } else if (id === "programs") {
            const sign = programAt(ch, y);
            if (sign?.program?.windows.length) {
                popouts.currentName = `program-${sign.modelData}`;
                popouts.currentCenter = Qt.binding(() => sign.mapToItem(root, 0, sign.implicitHeight / 2).y);
                popouts.hasCurrent = true;
            }
        } else if (id === "tray" && Config.bar.popouts.tray) {
            const tray = ch.item as Tray;
            if (!Config.bar.tray.compact || (tray.expanded && !tray.expandIcon.contains(mapToItem(tray.expandIcon, tray.implicitWidth / 2, y)))) {
                const index = Math.floor(((y - top - tray.padding * 2 + tray.spacing) / tray.layout.implicitHeight) * tray.items.count);
                const trayItem = tray.items.itemAt(index);
                if (trayItem) {
                    popouts.trayItem = (trayItem as TrayItem).modelData;
                    popouts.currentName = "traymenu";
                    popouts.currentCenter = Qt.binding(() => trayItem.mapToItem(root, 0, trayItem.implicitHeight / 2).y);
                    popouts.hasCurrent = true;
                } else {
                    popouts.hasCurrent = false;
                }
            } else {
                popouts.hasCurrent = false;
                tray.expanded = true;
            }
        } else if (id === "activeWindow" && Config.bar.popouts.activeWindow && Config.bar.activeWindow.showOnHover) {
            popouts.currentName = id.toLowerCase();
            popouts.currentCenter = (ch.item as Item).mapToItem(root, 0, (ch.item as Item).implicitHeight / 2).y ?? 0;
            popouts.hasCurrent = true;
        } else if (["logo", "clock", "power"].includes(id) && Config.bar.popouts.statusIcons) {
            popouts.currentName = `hint-${id}`;
            popouts.currentCenter = ch.y + ch.height / 2;
            popouts.hasCurrent = true;
        }
    }

    function handleWheel(y: real, angleDelta: point): void {
        const ch = childAt(width / 2, y) as EntryWrapper;
        if (ch?.entryId === "workspaces" && Config.bar.scrollActions.workspaces) {
            // Workspace scroll
            const mon = Hypr.monitorFor(screen);
            if (!mon || angleDelta.y === 0)
                return;

            const specialWs = Hypr.specialWorkspaceFor(mon)?.name;
            if (specialWs)
                Hypr.toggleSpecial(specialWs, mon.name);
            else
                Hypr.desktopCall("step", angleDelta.y > 0 ? -1 : 1, mon.name);
        } else if (y < screen.height / 2 && Config.bar.scrollActions.volume) {
            // Volume scroll on top half
            if (angleDelta.y > 0)
                Audio.incrementVolume();
            else if (angleDelta.y < 0)
                Audio.decrementVolume();
        } else if (Config.bar.scrollActions.brightness) {
            // Brightness scroll on bottom half
            const monitor = Brightness.getMonitorForScreen(screen);
            if (angleDelta.y > 0)
                monitor?.step(GlobalConfig.services.brightnessIncrement);
            else if (angleDelta.y < 0)
                monitor?.step(-GlobalConfig.services.brightnessIncrement);
        }
    }

    function openMenu(y: real): void {
        closeTray();
        popouts.hasCurrent = false;
        contextMenu.open(menuPart(y), y);
    }

    function programAt(entry: EntryWrapper, y: real): var {
        const signs = (entry.item as Programs).layout;
        return signs.childAt(signs.width / 2, mapToItem(signs, 0, y).y);
    }

    // What a right click at this height is on, for the menu
    function menuPart(y: real): string {
        const ch = childAt(width / 2, y) as EntryWrapper;
        if (ch?.entryId === "clock")
            return "clock";
        if (ch?.entryId === "programs")
            return `program:${programAt(ch, y)?.program?.key ?? ""}`;
        if (ch?.entryId !== "statusIcons")
            return "bar";
        const items = (ch.item as StatusIcons).items;
        const name = items.childAt(items.width / 2, mapToItem(items, 0, y).y)?.name ?? "";
        return ({ audio: "sound", network: "network", battery: "battery", kbLayout: "language", kblayout: "language" })[name] ?? "bar";
    }

    spacing: Tokens.spacing.medium

    // Backup power: what the other styles show in a panel is the popout of the battery here
    Connections {
        target: Reserve
        enabled: Look.own

        function onPanelChanged(): void {
            if (Reserve.panel !== root.screen.name)
                return;
            Reserve.panel = "";
            for (let i = 0; i < repeater.count; i++) {
                const signs = (repeater.itemAt(i) as EntryWrapper)?.item as StatusIcons;
                const icon = [...(signs?.items.children ?? [])].find(c => c.name === "battery");
                if (!icon)
                    continue;
                root.popouts.currentName = "battery";
                root.popouts.currentCenter = Qt.binding(() => icon.mapToItem(root, 0, icon.implicitHeight / 2).y);
                root.popouts.hasCurrent = true;
            }
        }
    }

    BarContextMenu {
        id: contextMenu

        bar: root
        screenName: root.screen.name
    }

    Repeater {
        id: repeater

        model: ScriptModel {
            values: {
                const all = root.Config.bar.entries.values.filter(e => e.enabled);
                if (!SettingsKit.services?.taskbar?.get("programs"))
                    return all;
                const at = all.findIndex(e => e.id === "workspaces");
                return [...all.slice(0, at + 1), root.programsEntry, ...all.slice(at + 1)];
            }
        }

        DelegateChooser {
            role: "id"

            DelegateChoice {
                roleValue: "spacer"
                delegate: EntryWrapper {
                    Layout.fillHeight: true
                }
            }
            DelegateChoice {
                roleValue: "logo"
                delegate: EntryWrapper {
                    OsIcon {
                        objectName: "taskbarLogo"
                    }
                }
            }
            DelegateChoice {
                roleValue: "workspaces"
                delegate: EntryWrapper {
                    Workspaces {
                        objectName: "taskbarWorkspaces"
                        screen: root.screen
                        fullscreen: root.fullscreen
                    }
                }
            }
            DelegateChoice {
                roleValue: "programs"
                delegate: EntryWrapper {
                    Programs {
                        screenName: root.screen.name
                        popouts: root.popouts.shared
                        onAsked: y => {
                            root.checkPopout(root.mapFromItem(null, 0, y).y);
                            root.popouts.shared.byDrag = true;
                        }
                    }
                }
            }
            DelegateChoice {
                roleValue: "activeWindow"
                delegate: EntryWrapper {
                    ActiveWindow {
                        objectName: "taskbarActiveWindow"
                        bar: root
                        monitor: Brightness.getMonitorForScreen(root.screen)
                    }
                }
            }
            DelegateChoice {
                roleValue: "tray"
                delegate: EntryWrapper {
                    Tray {
                        objectName: "taskbarTray"
                    }
                }
            }
            DelegateChoice {
                roleValue: "clock"
                delegate: EntryWrapper {
                    Clock {
                        objectName: "taskbarClock"
                    }
                }
            }
            DelegateChoice {
                roleValue: "statusIcons"
                delegate: EntryWrapper {
                    StatusIcons {
                        objectName: "taskbarStatusIcons"
                    }
                }
            }
            DelegateChoice {
                roleValue: "power"
                delegate: EntryWrapper {
                    Power {
                        objectName: "taskbarPowerButton"
                        screenState: root.screenState
                    }
                }
            }
        }
    }

    component EntryWrapper: Item {
        required property var modelData
        required property int index
        default property Item item
        readonly property string entryId: modelData.id

        Layout.topMargin: index === 0 ? root.vPadding : 0
        Layout.bottomMargin: index === repeater.count - 1 ? root.vPadding : 0
        Layout.alignment: Qt.AlignHCenter

        implicitWidth: item?.implicitWidth ?? 0
        implicitHeight: item?.implicitHeight ?? 0

        children: item
    }
}
