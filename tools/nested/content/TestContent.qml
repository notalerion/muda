import QtQuick
import Quickshell
import Quickshell.Hyprland

// Fills the prototype's stub services with content for screenshots. `look` adds it
// to a copy of the prototype. Item shapes are those of shell/profiles/Services.qml.
Scope {
    id: root

    required property var services
    required property var bus

    // As ProfileHost.qml does in the real shell: requests from the compositor
    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            const start = "muda-shell>>event>>";
            if (event.name === "custom" && event.data.startsWith(start))
                root.bus.emit(event.data.slice(start.length), "", null);
        }
    }

    readonly property var ids: ["org.kde.dolphin", "firefox", "kitty", "systemsettings", "org.kde.kwrite",
        "org.kde.kcalc", "org.kde.gwenview", "org.kde.kate", "gimp", "audacity", "blender", "cmake-gui"]
    // Only these, so shots do not depend on what else is installed
    readonly property var apps: DesktopEntries.applications.values.filter(e => ids.includes(e.id)).map(e => ({
                id: e.id,
                name: e.name,
                icon: e.icon,
                categories: e.categories
            }))

    // Taken outside a binding: one that reads title, workspace and lastIpcObject of a window crashes Quickshell (shell/services/Hypr.qml)
    property var windows: []

    function takeWindows(): void {
        windows = listWindows();
    }

    Instantiator {
        model: Hyprland.toplevels
        delegate: Connections {
            required property HyprlandToplevel modelData

            target: modelData

            function onLastIpcObjectChanged(): void {
                Qt.callLater(takeWindows);
            }
            function onTitleChanged(): void {
                Qt.callLater(takeWindows);
            }
            function onWorkspaceChanged(): void {
                Qt.callLater(takeWindows);
            }
            function onActivatedChanged(): void {
                Qt.callLater(takeWindows);
            }
        }
        onObjectAdded: Qt.callLater(takeWindows)
        onObjectRemoved: Qt.callLater(takeWindows)
    }

    function listWindows(): var {
        return Hyprland.toplevels.values.map(t => {
            const ipc = t.lastIpcObject ?? {};
            return {
                address: t.address,
                title: t.title,
                appId: String(ipc.class ?? ""),
                workspaceId: t.workspace?.id ?? 1,
                monitor: t.monitor?.name ?? "",
                isMinimized: false,
                activated: t.wayland?.activated ?? t.activated,
                floating: Boolean(ipc.floating),
                pinned: false,
                maximized: Number(ipc.fullscreen) === 1,
                focusHistoryId: Number(ipc.focusHistoryID ?? -1),
                x: ipc.at?.[0] ?? 0,
                y: ipc.at?.[1] ?? 0,
                width: ipc.size?.[0] ?? 0,
                height: ipc.size?.[1] ?? 0,
                wayland: t.wayland
            };
        });
    }

    function notification(id, appName, appIcon, summary, body, timeStr) {
        return {
            id: id,
            appName: appName,
            appIcon: appIcon,
            summary: summary,
            body: body,
            timeStr: timeStr,
            image: "",
            urgency: 1,
            actions: []
        };
    }

    Binding {
        target: root.services.wm
        property: "toplevels"
        value: root.windows
    }

    Binding {
        target: root.services.wm
        property: "focusedMonitor"
        value: Hyprland.focusedMonitor?.name ?? ""
    }

    Binding {
        target: root.services.apps
        property: "entries"
        value: root.apps
    }

    Component.onCompleted: {
        const s = root.services;
        Hyprland.refreshToplevels();
        s.apps.pinnedBar = root.ids.slice(0, 4);
        // Start of Windows chooses by itself until somebody pins something
        s.apps.favourites = Quickshell.env("MUDA_PROFILE") === "windows" ? [] : root.ids.slice(0, 10);
        s.audio.volume = 0.6;
        s.network.ssid = "Test network";
        s.power.hasBattery = true;
        s.power.batteryPercent = 80;
        s.tray.items = [["one", "Volume mixer", "audio-volume-high"], ["two", "Clipboard", "edit-paste"], ["three", "Updates", "system-software-update"]].map(t => ({
                    id: t[0],
                    title: t[1],
                    tooltipTitle: t[1],
                    icon: Quickshell.iconPath(t[2], true),
                    hasMenu: false,
                    item: null
                }));
        s.tray.pinnedIds = ["one"];
        const day = (offset, maxTemp, minTemp, weatherCode, icon) => ({
                    date: Qt.formatDate(new Date(Date.now() + offset * 86400000), "yyyy-MM-dd"),
                    maxTemp: maxTemp,
                    minTemp: minTemp,
                    weatherCode: weatherCode,
                    icon: icon
                });
        const weather = {
            city: "Springfield",
            temp: "12°C",
            feelsLike: "10°C",
            icon: "partly_cloudy_day",
            description: "Partly cloudy",
            humidity: 62,
            windSpeed: 14,
            sunrise: "07:42",
            sunset: "16:55",
            hours: [["partly_cloudy_day", 12, 0], ["cloud", 11, 10], ["rainy", 11, 60], ["rainy", 10, 70], ["cloud", 9, 20]].map((h, i) => ({ hour: (new Date().getHours() + i + 1) % 24, icon: h[0], temp: `${h[1]}°C`, rain: h[2] })),
            forecast: [day(0, 13, 6, 0, "clear_day"), day(1, 12, 5, 2, "partly_cloudy_day"), day(2, 10, 4, 3, "cloud"), day(3, 9, 3, 61, "rainy"), day(4, 2, -3, 71, "cloudy_snowing")]
        };
        // The stub may not have all of them
        for (const key in weather)
            if (key in s.weather)
                s.weather[key] = weather[key];
        s.wallpaper.current = Quickshell.env("TEST_WALLPAPER");
        s.notifications.list = [root.notification("1", "Firefox", "firefox", "Download complete", "report.pdf was saved to Downloads", "2m"), root.notification("2", "Calculator", "accessories-calculator", "Unit rates updated", "Currency rates are up to date", "8m"), root.notification("3", "KWrite", "kwrite", "File changed on disk", "notes.txt was changed by another program", "15m")];
        s.notifications.count = 3;
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (["activewindow", "openwindow", "closewindow", "movewindowv2", "changefloatingmode", "fullscreen"].includes(event.name))
                Hyprland.refreshToplevels();
        }
    }
}
