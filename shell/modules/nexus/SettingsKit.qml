// SPDX-License-Identifier: GPL-3.0-or-later
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n

QtObject {
    id: root

    property string activeStyle: ""
    property string kitDir: ""
    property var tokens: ({})
    property var kit: null
    property string lastError: ""
    property string appIcon: Quickshell.iconPath("preferences-system", true)
    property string userAvatar: ""

    // The services every style gets, set by the profile host
    property var services: null

    // Pages only this style has: kit.table = { homePage, pageUrl(index), pageIndex(name) }
    readonly property int firstKitPage: 1000
    readonly property int homePage: Number(root.kit?.table?.homePage ?? -1)

    function pageUrl(idx: int): string {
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
        const u = String(Quickshell.env("USER") || "").trim();
        return u !== "" ? u : Tr.tr("User");
    }

    readonly property FileView avatarProbe: FileView {
        preload: false
        blockLoading: true
        blockAllReads: true
        printErrors: false
    }

    Component.onCompleted: {
        const explicit = String(Quickshell.env("MUDA_USER_AVATAR") || "").trim();
        const home = String(Quickshell.env("HOME") || "").trim();
        const candidate = explicit !== "" ? explicit : (home !== "" ? `${home}/.face` : "");
        if (candidate === "")
            return;
        let failed = false;
        const onFail = () => { failed = true; };
        avatarProbe.loadFailed.connect(onFail);
        avatarProbe.path = candidate;
        avatarProbe.reload();
        avatarProbe.loadFailed.disconnect(onFail);
        if (!failed && avatarProbe.loaded)
            root.userAvatar = candidate.startsWith("file://") ? candidate : `file://${candidate}`;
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

    function reset(): void {
        if (root.kit) {
            root.kit.destroy();
            root.kit = null;
        }
        root.activeStyle = "";
        root.kitDir = "";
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
        if (comp.status !== Component.Ready) {
            root.lastError = comp.status === Component.Error ? comp.errorString().trim() : "kit not ready";
            if (root.kit) {
                root.kit.destroy();
                root.kit = null;
            }
            comp.destroy();
            root.activeStyle = cleanStyle;
            root.kitDir = cleanDir;
            root.tokens = mergedTokens;
            return false;
        }

        const obj = comp.createObject(root, {
            tokens: mergedTokens
        });
        comp.destroy();
        if (!obj) {
            root.lastError = "failed to instantiate Kit.qml";
            if (root.kit) {
                root.kit.destroy();
                root.kit = null;
            }
            root.activeStyle = cleanStyle;
            root.kitDir = cleanDir;
            root.tokens = mergedTokens;
            return false;
        }

        if (root.kit)
            root.kit.destroy();
        if ("translate" in obj)
            obj.translate = s => Tr.tr(s);
        if ("privateFiles" in obj)
            obj.privateFiles = root.findFiles(obj.privatePictures, obj.pictureFiles);
        root.kit = obj;
        root.activeStyle = cleanStyle;
        root.kitDir = cleanDir;
        root.tokens = mergedTokens;
        root.lastError = "";
        return true;
    }

    // Colours changed, the style did not: pages stay as they are
    function updateTokens(tokens: var): void {
        if (!root.kit)
            return;
        root.tokens = tokens;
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
