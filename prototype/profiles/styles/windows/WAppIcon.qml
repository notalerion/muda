// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Item {
    id: root

    required property string iconName
    property bool separateLightDark: false
    property bool tryCustomIcon: true
    property real implicitSize: 24
    property color color: Looks.colors.fg
    property bool dark: Looks.dark
    property string fallback: root.iconName
    property var services: Looks.services
    property bool customFailed: false
    property bool broken: false

    // services.apps.iconFor() already returns an address, not a name
    function isAddress(name: string): bool {
        return /^(\/|file:|image:)/.test(name);
    }

    readonly property string resolvedFallback: {
        if (root.fallback === "")
            return "";
        // The one lookup of all styles; a file that cannot be read gives the neutral picture
        return root.broken ? root.services?.apps?.genericIcon ?? "" : root.services?.apps?.iconFor(root.fallback) ?? "";
    }

    readonly property bool hasCustomSvg: ["start-here", "system-search", "task-view", "widgets"].includes(root.iconName)

    property url source: {
        if (root.iconName === "")
            return "";
        if (root.tryCustomIcon && root.hasCustomSvg && !root.customFailed && !root.isAddress(root.iconName)) {
            const suffix = !root.separateLightDark ? "" : (root.dark ? "-dark" : "-light");
            return `${Looks.iconsPath}/${root.iconName}${suffix}.svg`;
        }
        return root.resolvedFallback;
    }

    implicitWidth: root.implicitSize
    implicitHeight: root.implicitSize

    onIconNameChanged: {
        root.customFailed = false;
        root.broken = false;
    }
    onSeparateLightDarkChanged: root.customFailed = false

    // An app without an icon gets a neutral glyph, never an empty button
    Loader {
        anchors.fill: parent
        active: root.source.toString() === "" && root.iconName !== ""
        sourceComponent: FluentIcon {
            icon: "app-generic"
            color: root.color
        }
    }

    Image {
        anchors.fill: parent
        source: root.source
        mipmap: Looks.isThemeIcon(root.source)
        fillMode: Image.PreserveAspectFit
        smooth: true
        asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
        sourceSize: {
            // qmllint disable missing-property
            const dpr = root.QsWindow.window?.devicePixelRatio ?? 1;
            // qmllint enable missing-property
            const pixels = Math.max(1, Math.round(root.width * dpr));
            const wanted = Looks.iconPixels(root.source, pixels);
            return Qt.size(wanted, wanted);
        }
        onStatusChanged: {
            if (status !== Image.Error)
                return;
            if (root.tryCustomIcon && !root.customFailed)
                root.customFailed = true;
            else
                root.broken = true;
        }
    }
}
