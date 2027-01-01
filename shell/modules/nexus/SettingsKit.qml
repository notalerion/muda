// SPDX-License-Identifier: GPL-3.0-or-later
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.services
import qs.utils

QtObject {
    id: root

    property string activeStyle: ""
    property string kitDir: ""
    property bool picturesFound: false
    property var tokens: ({})
    property var kit: null
    property string lastError: ""
    property string appIcon: Quickshell.iconPath("preferences-system", true)
    readonly property string userAvatar: UserPicture.source

    // The services every style gets, set by the profile host
    property var services: null

    // Pages only this style has: kit.table = { homePage, pageUrl(index), pageIndex(name) }
    readonly property int firstKitPage: 1000
    readonly property int homePage: Number(root.kit?.table?.homePage ?? -1)

    // A page written once for all styles, in pages/
    function sharedUrl(idx: int): string {
        const shared = idx >= root.firstKitPage ? root.kit?.table?.page(idx)?.shared : PageRegistry.pages[idx]?.file;
        return shared ? Qt.resolvedUrl(`pages/${shared}`).toString() : "";
    }

    function pageUrl(idx: int): string {
        const shared = root.sharedUrl(idx);
        if (shared !== "")
            return shared;
        const table = root.kit?.table;
        return idx >= root.firstKitPage && table ? String(table.pageUrl(idx) ?? "") : "";
    }

    // The page a style has in place of one of ours; -1 for none
    function replacement(idx: int): int {
        return Number(root.kit?.table?.replacement?.(idx) ?? -1);
    }

    function pageIndex(name: string): int {
        const table = root.kit?.table;
        return table ? Number(table.pageIndex(name) ?? -1) : -1;
    }

    readonly property bool active: root.kit !== null
    readonly property string userName: {
        const u = String(root.services?.system?.displayName || Quickshell.env("USER") || "").trim();
        return u !== "" ? u : Tr.tr("User");
    }

    readonly property var strings: ({
        appTitle: Tr.tr("Settings"),
        searchPlaceholder: Tr.tr("Find a setting"),
        localAccount: Tr.tr("Local account"),
        on: Tr.tr("On"),
        off: Tr.tr("Off"),
        defaultLabel: Tr.tr("Default")
    })

    // One reader per file: a used one keeps the text of the file before when the next is missing
    readonly property Component pictureProbe: Component {
        FileView {
            preload: false
            blockLoading: true
            printErrors: false
        }
    }

    // Which of the files are in the folder: { name: url }. For a kit's private pictures
    function findFiles(folder: string, names: var): var {
        const found = ({});
        for (const name of names) {
            const probe = root.pictureProbe.createObject(root, {
                path: `${folder}/${name}`
            }) as FileView;
            if (probe.text() !== "")
                found[name] = `file://${probe.path}`;
            probe.destroy();
        }
        return found;
    }

    function fillPictures(kit: var): void {
        if (kit && "privateFiles" in kit)
            kit.privateFiles = root.findFiles(kit.privatePictures, kit.pictureFiles);
    }

    function findPicturesOnce(): void {
        if (root.picturesFound)
            return;
        root.picturesFound = true;
        root.fillPictures(root.kit);
    }

    function reset(): void {
        const before = root.kit;
        root.activeStyle = "";
        root.kitDir = "";
        root.kit = null;
        before?.destroy();
        root.tokens = ({});
        root.lastError = "";
    }

    function apply(styleName: string, kitDirUrl: string, nextTokens: var): bool {
        const cleanStyle = String(styleName ?? "").trim();
        const cleanDir = String(kitDirUrl ?? "").replace(/\/+$/, "");
        const mergedTokens = (nextTokens && typeof nextTokens === "object") ? nextTokens : ({});

        if (cleanStyle === "" || cleanDir === "") {
            root.reset();
            return false;
        }

        const comp = Qt.createComponent(`${cleanDir}/Kit.qml`, Component.PreferSynchronous);
        const made = comp.status === Component.Ready ? comp.createObject(root, { tokens: mergedTokens, translate: s => Tr.tr(s), registry: PageRegistry }) : null;
        root.lastError = made ? "" : comp.errorString().trim() || "Kit.qml cannot be made";
        comp.destroy();
        if (made && "themeIcon" in made)
            made.themeIcon = name => Icons.apps.icon(name);
        root.picturesFound = WindowFactory.count > 0;
        if (root.picturesFound)
            root.fillPictures(made);

        const before = root.kit;
        root.activeStyle = cleanStyle;
        root.tokens = mergedTokens;
        root.kit = made;
        root.kitDir = cleanDir;
        if (before)
            before.destroy();
        return made !== null;
    }

    // Colours changed, the style did not: pages stay as they are
    function updateTokens(tokens: var): void {
        root.tokens = tokens;
        if (root.kit)
            root.kit.tokens = tokens;
    }

    function componentUrl(name: string): url {
        const controls = root.kit?.controls;
        if (!controls || !controls[name])
            return "";
        return controls[name];
    }

    function hasComponent(name: string): bool {
        return root.componentUrl(name).toString() !== "";
    }

    function icon(materialName: string): string {
        if (root.kit && typeof root.kit.icon === "function")
            return String(root.kit.icon(materialName) ?? "");
        return "";
    }

    function devicePicture(words: string, other = ""): string {
        return String(root.kit?.devicePictureOf?.(words, other) ?? "");
    }

    function pagePicture(name: string): string {
        return String(root.kit?.navPicture?.(name) ?? "");
    }

    function colorValue(prop: string, fallback: color): color {
        if (root.kit && root.kit[prop] !== undefined && root.kit[prop] !== null)
            return root.kit[prop];
        return fallback;
    }

    function numberValue(prop: string, fallback: real): real {
        if (root.kit && root.kit[prop] !== undefined && root.kit[prop] !== null)
            return Number(root.kit[prop]);
        return fallback;
    }
}
