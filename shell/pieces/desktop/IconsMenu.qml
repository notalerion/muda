// SPDX-License-Identifier: GPL-3.0-or-later
// What the right-click menus of the desktop contain; how they look and move: ContextMenu.
pragma ComponentBehavior: Bound

import QtQuick

ContextMenu {
    id: root

    required property string targetType // "desktop" | "item" | "recycleBin" | "drive" | "pc"
    required property var target
    required property int targetCount
    // Size, order and arranging of this screen, and whether there are others
    property var view: ({})
    property bool severalScreens: false

    readonly property var files: root.services?.files ?? null
    readonly property bool isDir: Boolean(root.target?.isDir)
    readonly property bool several: root.targetCount > 1
    readonly property string path: String(root.target?.path ?? "")
    readonly property var apps: root.files?.openWith?.path === root.path ? (root.files.openWith.apps ?? []) : []
    readonly property bool canPaste: Boolean(root.files?.canPaste)
    readonly property bool canShare: Boolean(root.services?.near) && !root.services.near.shut || Boolean(root.files?.canShare) && !root.isDir

    readonly property var line: ({ sep: true })
    readonly property var more: ({ id: "more", label: root.tr("Show more options"), icon: "more-options" })

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    // Picture of the icon theme; empty when it has none
    function themed(name: string): string {
        return name === "" ? "" : String(root.services?.apps?.iconNamed(name) ?? "");
    }

    buttons: {
        if (root.targetType === "item")
            return [
                { id: "cut", label: root.tr("Cut"), icon: "cut" },
                { id: "copy", label: root.tr("Copy"), icon: "copy" },
                { id: "rename", label: root.tr("Rename"), icon: "rename", enabled: !root.several },
                { id: "share", label: root.tr("Share"), icon: "share", enabled: root.canShare },
                { id: "trash", label: root.tr("Delete"), icon: "delete" }
            ];
        if (root.targetType === "desktop" && root.canPaste)
            return [{ id: "paste", label: root.tr("Paste"), icon: "paste" }];
        return [];
    }

    rows: {
        if (root.targetType === "recycleBin")
            return [
                { id: "open", label: root.tr("Open"), image: root.themed(String(root.target?.iconName ?? "")), shortcut: "Enter" },
                { id: "emptyTrash", label: root.tr("Empty Recycle Bin"), icon: "delete" },
                root.line,
                { id: "properties", label: root.tr("Properties"), icon: "properties", shortcut: "Alt+Enter" }
            ];
        if (root.targetType === "pc")
            return [
                { id: "open", label: root.tr("Open"), image: root.themed("computer"), shortcut: "Enter" },
                root.line,
                { id: "properties", label: root.tr("Properties"), icon: "properties", shortcut: "Alt+Enter" }
            ];
        if (root.targetType === "drive")
            return [
                { id: "open", label: root.tr("Open"), image: root.themed(String(root.target?.iconName ?? "")), shortcut: "Enter" },
                { id: "eject", label: root.tr("Eject") },
                { id: "formatDrive", label: root.tr("Format...") }
            ];
        if (root.targetType === "item")
            return root.classic ? root.oldItemRows() : root.itemRows();
        return root.classic ? root.oldDesktopRows() : root.desktopRows();
    }

    function desktopRows(): var {
        return [
            { id: "view", label: root.tr("View"), icon: "view", submenu: root.viewRows() },
            { id: "sort", label: root.tr("Sort by"), icon: "sort", submenu: root.sortRows() },
            { id: "refresh", label: root.tr("Refresh"), icon: "refresh" },
            root.line
        ].concat(root.undoRows("undo"), [
            { id: "new", label: root.tr("New"), icon: "new", submenu: root.newRows() },
            root.line,
            { id: "displaySettings", label: root.tr("Display settings"), icon: "display-settings" },
            { id: "personalize", label: root.tr("Personalize"), icon: "personalize" },
            { id: "editDesktop", label: root.tr("Edit desktop widgets"), icon: "widgets", enabled: Boolean(root.services?.widgets?.engine) },
            root.line,
            { id: "openTerminal", label: root.tr("Open in Terminal"), image: root.terminalPicture() },
            root.line,
            root.more
        ]);
    }

    function undoRows(icon: string): var {
        const label = ({
            Delete: root.tr("Undo Delete"),
            Rename: root.tr("Undo Rename"),
            Move: root.tr("Undo Move"),
            Copy: root.tr("Undo Copy"),
            New: root.tr("Undo New")
        })[root.files?.undoAction ?? ""];
        return label ? [{ id: "undo", label: label, icon: icon, shortcut: "Ctrl+Z" }] : [];
    }

    function terminalPicture(): string {
        return String(root.services?.apps?.iconFor("terminal") ?? "");
    }

    function viewRows(): var {
        const size = String(root.view.iconSize ?? "medium");
        return [
            { id: "size.large", label: root.tr("Large icons"), icon: "large-icons", radio: size === "large", shortcut: "Ctrl+Shift+2" },
            { id: "size.medium", label: root.tr("Medium icons"), icon: "medium-icons", radio: size === "medium", shortcut: "Ctrl+Shift+3" },
            { id: "size.small", label: root.tr("Small icons"), icon: "small-icons", radio: size === "small", shortcut: "Ctrl+Shift+4" },
            root.line,
            { id: "flip.autoArrange", label: root.tr("Auto arrange icons"), icon: "auto-arrange", checked: Boolean(root.view.autoArrange) },
            { id: "flip.alignToGrid", label: root.tr("Align icons to grid"), icon: "align-grid", checked: root.view.alignToGrid !== false },
            root.line,
            { id: "flip.showIcons", label: root.tr("Show desktop icons"), icon: "desktop-icons", checked: root.view.showIcons !== false }
        ].concat(root.severalScreens ? root.screenRows() : []);
    }

    function screenRows(): var {
        const on = String(root.files?.iconsOn ?? "own");
        return [
            root.line,
            { id: "on.own", label: root.tr("Icons on every display, each its own"), radio: on === "own" },
            { id: "on.main", label: root.tr("Icons on the main display only"), radio: on === "main" },
            { id: "on.same", label: root.tr("Same icons on all displays"), radio: on === "same" },
            root.line,
            { id: "alike", label: root.tr("Same view on all displays"), checked: !root.files?.perScreen }
        ];
    }

    function sortRows(): var {
        const by = String(root.view.sortBy ?? "name");
        return [["name", root.tr("Name")], ["size", root.tr("Size")], ["type", root.tr("Item type")], ["mtime", root.tr("Date modified")]]
            .map(([key, label]) => ({ id: `sort.${key}`, label: label, radio: by === key }));
    }

    function newRows(): var {
        const templates = (root.files?.templates ?? []).map(name => ({
            id: `template.${name}`,
            label: name.replace(/(.)\.[^.]*$/, "$1"),
            image: root.themed("text-x-generic")
        }));
        return [
            { id: "new.folder", label: root.tr("Folder"), image: root.themed("folder") },
            { id: "shortcut", label: root.tr("Shortcut"), icon: "shortcut" },
            root.line,
            { id: "new.text", label: root.tr("Text Document"), image: root.themed("text-x-generic") },
            { id: "new.zip", label: root.tr("Compressed (zipped) Folder"), image: root.themed("application-zip") || root.themed("package-x-generic") }
        ].concat(templates);
    }

    function openWithRows(): var {
        return root.apps.map(app => ({ id: `openWith.${app.id}`, label: app.name, image: String(root.services?.apps?.iconFor(app.icon || app.id) ?? "") }))
            .concat(root.apps.length > 0 ? [root.line] : [], [{ id: "chooseApp", label: root.tr("Choose another app") }]);
    }

    function openRow(): var {
        const app = root.isDir || root.target?.isShortcut ? null : root.apps[0];
        const image = app ? String(root.services?.apps?.iconFor(app.icon || app.id) ?? "") : root.themed(String(root.target?.iconName ?? ""));
        return { id: "open", label: root.tr("Open"), image: image, shortcut: "Enter" };
    }

    function itemRows(): var {
        const list = [root.openRow()];
        if (!root.isDir && !root.target?.isShortcut && !root.several)
            list.push({ id: "openWith", label: root.tr("Open with"), icon: "open-with", submenu: root.openWithRows() });
        if (root.isDir && !root.several)
            list.push({ id: "openTerminal", label: root.tr("Open in Terminal"), image: root.terminalPicture() });
        if (!root.isDir)
            list.push({ id: "mail", label: root.tr("Send by mail"), image: root.themed("mail-send") });
        list.push(
            { id: "compress", label: root.tr("Compress to"), icon: "zip", submenu: root.compressRows() },
            { id: "copyPath", label: root.tr("Copy as path"), icon: "copy-path", shortcut: "Ctrl+Shift+C" },
            { id: "properties", label: root.tr("Properties"), icon: "properties", shortcut: "Alt+Enter" },
            root.line, root.more);
        return list;
    }

    function compressRows(): var {
        return [
            { id: "compress.zip", label: root.tr("ZIP File") },
            { id: "compress.tar", label: root.tr("TAR File") }
        ];
    }

    // Behind "Show more options": the menu of older Windows versions
    function oldDesktopRows(): var {
        return [
            { id: "view", label: root.tr("View"), submenu: root.viewRows() },
            { id: "sort", label: root.tr("Sort by"), submenu: root.sortRows() },
            { id: "refresh", label: root.tr("Refresh") },
            root.line,
            { id: "paste", label: root.tr("Paste"), enabled: root.canPaste },
            { id: "pasteLinks", label: root.tr("Paste shortcut"), enabled: Boolean(root.files?.hasClipboardFiles) }
        ].concat(root.undoRows(""), [
            root.line,
            { id: "new", label: root.tr("New"), submenu: root.newRows() },
            root.line,
            { id: "displaySettings", label: root.tr("Display settings") },
            { id: "personalize", label: root.tr("Personalize") }
        ], root.skin.oneList ? [
            { id: "editDesktop", label: root.tr("Edit desktop widgets"), enabled: Boolean(root.services?.widgets?.engine) },
            root.line,
            { id: "openTerminal", label: root.tr("Open in Terminal") }
        ] : []);
    }

    function oldItemRows(): var {
        const list = [{ id: "open", label: root.tr("Open") }];
        if (!root.isDir && !root.target?.isShortcut && !root.several)
            list.push({ id: "openWith", label: root.tr("Open with"), submenu: root.openWithRows() });
        list.push({ id: "share", label: root.tr("Share"), enabled: root.canShare });
        if (!root.isDir)
            list.push({ id: "mail", label: root.tr("Send by mail") });
        list.push(
            root.line,
            { id: "copyPath", label: root.tr("Copy as path") },
            { id: "compress", label: root.tr("Compress to"), submenu: root.compressRows() },
            root.line,
            { id: "cut", label: root.tr("Cut") },
            { id: "copy", label: root.tr("Copy") },
            root.line,
            { id: "link", label: root.tr("Create shortcut") },
            { id: "trash", label: root.tr("Delete") },
            { id: "rename", label: root.tr("Rename"), enabled: !root.several },
            root.line,
            { id: "properties", label: root.tr("Properties") });
        return list;
    }
}
