// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// Settings pages that only this style has (files beside this one); numbers from 1000 on
QtObject {
    id: root

    property var kit: null

    readonly property int homePage: -1
    // replaces: icon of the page of the shell whose place it takes
    readonly property var own: [
        { index: 1002, name: "bluetooth", file: "DevicesPage.qml", label: root.kit?.tr("Bluetooth") ?? "Bluetooth", icon: "bluetooth", replaces: "devices_other", description: "devices headphones mouse keyboard pair" },
        { index: 1003, name: "network", file: "NetworkPage.qml", label: root.kit?.tr("Network") ?? "Network", icon: "wifi", replaces: "wifi", description: "wi-fi wifi cable ethernet vpn airplane address dns" },
        { index: 1020, name: "display", file: "DisplayPage.qml", label: root.kit?.tr("Display") ?? "Display", icon: "monitor", description: "screen resolution refresh rate scale orientation rotate arrange night light brightness" },
        { index: 1079, name: "known", file: "KnownPage.qml", label: root.kit?.tr("Places") ?? "Places", icon: "bookmark", description: "known screens places monitor projector tv home school work dock sound device export" },
        { index: 1022, name: "power", file: "PowerPage.qml", label: root.kit?.tr("Power") ?? "Power", icon: "power", description: "screen off lock sleep hibernate battery lid button keep awake" },
        { index: 1054, name: "taskbar", file: "BarPage.qml", label: root.kit?.tr("Bar") ?? "Bar", icon: "dock_to_bottom", description: "taskbar clock seconds transparent floating height" },
        { index: 1051, name: "colors", file: "ColorsPage.qml", label: root.kit?.tr("Colors") ?? "Colors", icon: "palette", description: "accent color colour acento cor red" }
    ]

    function page(idx: int): var {
        return root.own.find(p => p.index === idx) ?? null;
    }

    function pageUrl(idx: int): string {
        const p = root.page(idx);
        return p ? Qt.resolvedUrl(p.file).toString() : "";
    }

    function pageIndex(name: string): int {
        return root.own.find(p => p.name === name)?.index ?? ({ battery: 1022, wifi: 1003, devices: 1002 })[name] ?? -1;
    }

    function pageTitle(idx: int): string {
        return root.page(idx)?.label ?? "";
    }

    function navPages(): var {
        return root.own.map(p => ({
                    origIndex: p.index,
                    label: p.label,
                    icon: p.icon,
                    replaces: p.replaces ?? "",
                    description: p.description
                }));
    }
}
