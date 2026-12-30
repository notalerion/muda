// SPDX-License-Identifier: GPL-3.0-or-later
// Caelestia default-style wallpaper picker:
// per-screen / portrait-aware wallpaper browser consuming services.wallpaper with zero idle wakeups.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    property bool perScreenMode: false
    property string orientFilter: "all"
    property string selectedCategory: ""
    property string queryText: ""
    property int selectedIndex: 0
    property bool previewDirty: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0

    readonly property string screenNameKey: root.screen ? root.screen.name : ""
    readonly property int effWidth: root.width > 0 ? root.width : (root.screen ? root.screen.width : 1920)
    readonly property int effHeight: root.height > 0 ? root.height : (root.screen ? root.screen.height : 1080)
    readonly property bool portraitScreen: root.effHeight > root.effWidth
    readonly property bool lightMode: (root.tokens?.mode ?? "dark") === "light"

    readonly property color bgCol: root.tokens?.bg ?? (root.lightMode ? "#f5f4f8" : "#141318")
    readonly property color surfCol: root.tokens?.surface ?? (root.lightMode ? "#ffffff" : "#1f1e25")
    readonly property color surfAltCol: root.lightMode ? "#ebe8f2" : "#292731"
    readonly property color fgCol: root.tokens?.fg ?? (root.lightMode ? "#1b1a20" : "#e6e1e9")
    readonly property color mutedCol: root.tokens?.muted ?? (root.lightMode ? "#666270" : "#96909e")
    readonly property color accentCol: root.tokens?.accent ?? "#cba6f7"
    readonly property color accentInkCol: root.lightMode ? "#ffffff" : "#1d1528"
    readonly property color borderCol: root.tokens?.border ?? (root.lightMode ? "#dad5e2" : "#34313e")

    readonly property int panelRadius: Math.max(16, Number(root.tokens?.radius ?? 24))
    readonly property int panelWidth: Math.max(320, Math.min(Number(root.tokens?.width ?? 760), Math.max(320, root.width - 36)))
    readonly property int panelHeight: Math.max(280, Math.min(Number(root.tokens?.height ?? 520), Math.max(280, root.height - 64)))
    readonly property int cols: Math.max(2, Math.min(4, Math.floor((root.panelWidth - 44) / 176)))

    readonly property string targetScreenArg: root.perScreenMode ? root.screenNameKey : ""
    readonly property bool screenHasOverride: Boolean(
        root.services?.wallpaper && typeof root.services.wallpaper.hasScreenOverride === "function"
        && root.services.wallpaper.hasScreenOverride(root.screenNameKey)
    )
    readonly property string activeScreenPath: {
        const wp = root.services?.wallpaper;
        if (!wp)
            return "";
        if (typeof wp.forScreen === "function")
            return String(wp.forScreen(root.screenNameKey) ?? "");
        return String(wp.current ?? "");
    }

    readonly property var sourceEntries: {
        if (!root.visible)
            return [];
        const wp = root.services?.wallpaper;
        const raw = (wp && typeof wp.search === "function")
            ? wp.search(root.queryText)
            : (wp?.entries ?? []);
        const out = [];
        if (raw && typeof raw.length === "number") {
            for (let i = 0; i < raw.length; i++) {
                const e = raw[i];
                if (!e || !e.path)
                    continue;
                const p = String(e.path);
                const fname = String(e.name ?? p.slice(p.lastIndexOf("/") + 1));
                const bname = String(e.baseName ?? fname.replace(/\.[^.]+$/, ""));
                out.push({
                    id: p,
                    path: p,
                    name: fname,
                    baseName: bname !== "" ? bname : fname,
                    category: String(e.category ?? ""),
                    orientation: String(e.orientation ?? "landscape"),
                    isImage: e.isImage !== false
                });
            }
        }
        if (out.length === 0 && root.queryText.trim() === "" && root.activeScreenPath !== "") {
            const p = root.activeScreenPath;
            const fname = p.slice(p.lastIndexOf("/") + 1);
            const bname = fname.replace(/\.[^.]+$/, "");
            out.push({
                id: p,
                path: p,
                name: fname,
                baseName: bname !== "" ? bname : "wallpaper",
                category: "",
                orientation: root.portraitScreen ? "portrait" : "landscape",
                isImage: true
            });
        }
        return out;
    }

    readonly property var categories: {
        if (!root.visible)
            return [];
        const seen = ({});
        const list = [{ id: "__all__", key: "", label: root.tr("All") }];
        const all = root.services?.wallpaper?.entries ?? [];
        if (all && typeof all.length === "number") {
            for (let i = 0; i < all.length; i++) {
                const cat = String(all[i]?.category ?? "").trim();
                if (cat !== "" && !seen[cat]) {
                    seen[cat] = true;
                    list.push({ id: `cat:${cat}`, key: cat, label: cat });
                }
            }
        }
        return list;
    }

    readonly property var filteredEntries: {
        const list = [];
        for (let i = 0; i < root.sourceEntries.length; i++) {
            const item = root.sourceEntries[i];
            if (root.selectedCategory !== "" && item.category !== root.selectedCategory)
                continue;
            if (root.orientFilter !== "all" && item.orientation !== root.orientFilter)
                continue;
            list.push(item);
        }
        return list;
    }

    readonly property var gridRows: {
        const rows = [];
        const c = root.cols;
        for (let i = 0; i < root.filteredEntries.length; i += c) {
            const slice = [];
            for (let j = 0; j < c && (i + j) < root.filteredEntries.length; j++)
                slice.push(Object.assign({}, root.filteredEntries[i + j], { flatIdx: i + j }));
            rows.push({ id: `row:${i}`, items: slice });
        }
        return rows;
    }

    readonly property var currentItem: (root.filteredEntries.length > 0)
        ? (root.filteredEntries[Math.max(0, Math.min(root.filteredEntries.length - 1, root.selectedIndex))] ?? null)
        : null

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    function still(path: string): string {
        return root.fileUrl(root.services?.wallpaper?.stillOf?.(path) ?? path);
    }

    function fileUrl(path: string): string {
        if (path === "")
            return "";
        return (path.startsWith("file://") || path.startsWith("image://")) ? path : `file://${path}`;
    }

    function syncInitialSelection(): void {
        const target = root.activeScreenPath;
        for (let i = 0; i < root.filteredEntries.length; i++) {
            if (root.filteredEntries[i].path === target) {
                root.selectedIndex = i;
                return;
            }
        }
        root.selectedIndex = 0;
    }

    function previewSelected(): void {
        const it = root.currentItem;
        if (!it || !root.services?.wallpaper || typeof root.services.wallpaper.setWallpaper !== "function")
            return;
        root.previewDirty = true;
        root.services.wallpaper.setWallpaper(it.path, root.targetScreenArg, false);
    }

    signal scrollRowRequested(int rowIdx)

    function moveSelection(delta: int): void {
        const n = root.filteredEntries.length;
        if (n === 0 || delta === 0)
            return;
        root.selectedIndex = Math.max(0, Math.min(n - 1, root.selectedIndex + delta));
        const rowIdx = Math.floor(root.selectedIndex / root.cols);
        root.scrollRowRequested(rowIdx);
        root.previewSelected();
    }

    function pickRandom(): void {
        const wp = root.services?.wallpaper;
        if (!wp || typeof wp.setRandom !== "function")
            return;
        root.previewDirty = true;
        wp.setRandom(root.targetScreenArg, root.portraitScreen && root.perScreenMode, false);
        root.syncInitialSelection();
    }

    function applyAndClose(): void {
        const it = root.currentItem;
        const wp = root.services?.wallpaper;
        if (it && wp && typeof wp.setWallpaper === "function")
            wp.setWallpaper(it.path, root.targetScreenArg, true);
        else if (wp && typeof wp.commit === "function")
            wp.commit();
        root.previewDirty = false;
        root.bus.close("wallpaper", root.screenNameKey);
    }

    function cancelAndClose(): void {
        if (root.previewDirty && root.services?.wallpaper && typeof root.services.wallpaper.reset === "function")
            root.services.wallpaper.reset();
        root.previewDirty = false;
        root.bus.close("wallpaper", root.screenNameKey);
    }

    visible: root.committed && root.open
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-wallpaper-default"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Component.onCompleted: {
        if (root.bus && typeof root.bus.isOpen === "function")
            root.open = Boolean(root.bus.isOpen("wallpaper", root.screenNameKey));
    }

    Component.onDestruction: {
        if (root.previewDirty && root.services?.wallpaper && typeof root.services.wallpaper.reset === "function")
            root.services.wallpaper.reset();
    }

    onVisibleChanged: {
        if (root.visible) {
            root.previewDirty = false;
            root.queryText = "";
            root.selectedCategory = "";
            root.orientFilter = "all";
            root.perScreenMode = root.screenHasOverride || root.portraitScreen;
            root.syncInitialSelection();
        }
    }

    onPortraitScreenChanged: {
        if (root.visible && !root.previewDirty && root.portraitScreen)
            root.perScreenMode = true;
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === "wallpaper" && (screenName === "" || screenName === root.screenNameKey))
                root.open = isOpen;
        }
    }

    Loader {
        anchors.fill: parent
        active: root.visible

        sourceComponent: FocusScope {
            anchors.fill: parent
            focus: root.visible

            Connections {
                target: root

                function onScrollRowRequested(rowIdx: int): void {
                    wallRowsView.positionViewAtIndex(rowIdx, ListView.Contain);
                }
            }

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.45)

            MouseArea {
                anchors.fill: parent
                onClicked: root.cancelAndClose()
            }
        }

        Rectangle {
            id: card

            anchors.centerIn: parent
            width: root.panelWidth
            height: root.panelHeight
            radius: root.panelRadius
            color: root.bgCol
            border {
                width: 1
                color: root.borderCol
            }

            MouseArea {
                anchors.fill: parent
            }

            Column {
                anchors {
                    fill: parent
                    margins: 20
                }
                spacing: 12

                // Header + Search + Random
                Row {
                    width: parent.width
                    spacing: 10

                    Rectangle {
                        width: parent.width - randomBtn.width - applyBtn.width - 20
                        height: 38
                        radius: 19
                        color: root.surfCol
                        border {
                            width: 1
                            color: searchInput.activeFocus ? root.accentCol : root.borderCol
                        }

                        TextInput {
                            id: searchInput

                            anchors {
                                fill: parent
                                leftMargin: 16
                                rightMargin: 16
                            }
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            color: root.fgCol
                            selectionColor: root.accentCol
                            selectedTextColor: root.accentInkCol
                            font.pixelSize: 14
                            Component.onCompleted: {
                                if (root.visible)
                                    forceActiveFocus();
                            }
                            onTextChanged: {
                                root.queryText = searchInput.text;
                                root.selectedIndex = 0;
                            }

                            Text {
                                visible: searchInput.text.length === 0
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: root.tr("Search wallpapers…")
                                font.pixelSize: 14
                                color: root.mutedCol
                            }

                            Keys.onPressed: event => {
                                if (event.key === Qt.Key_Escape) {
                                    root.cancelAndClose();
                                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    root.applyAndClose();
                                } else if (event.key === Qt.Key_Down) {
                                    root.moveSelection(root.cols);
                                } else if (event.key === Qt.Key_Up) {
                                    root.moveSelection(-root.cols);
                                } else if (event.key === Qt.Key_Right && (searchInput.text.length === 0 || searchInput.cursorPosition === searchInput.text.length)) {
                                    root.moveSelection(1);
                                } else if (event.key === Qt.Key_Left && (searchInput.text.length === 0 || searchInput.cursorPosition === 0)) {
                                    root.moveSelection(-1);
                                } else if (event.key === Qt.Key_Tab) {
                                    root.perScreenMode = !root.perScreenMode;
                                } else {
                                    return;
                                }
                                event.accepted = true;
                            }
                        }
                    }

                    PillButton {
                        id: randomBtn

                        text: root.tr("Random")
                        highlighted: false
                        onClicked: root.pickRandom()
                    }

                    PillButton {
                        id: applyBtn

                        text: root.tr("Apply")
                        highlighted: true
                        onClicked: root.applyAndClose()
                    }
                }

                // Target scope + Orientation filter row
                Row {
                    width: parent.width
                    spacing: 8

                    PillButton {
                        text: root.tr("All screens")
                        highlighted: !root.perScreenMode
                        compact: true
                        onClicked: root.perScreenMode = false
                    }

                    PillButton {
                        text: root.screenNameKey !== ""
                            ? `${root.tr("Only")} ${root.screenNameKey}${root.portraitScreen ? " (" + root.tr("Portrait") + ")" : ""}`
                            : root.tr("This screen")
                        highlighted: root.perScreenMode
                        compact: true
                        onClicked: root.perScreenMode = true
                    }

                    PillButton {
                        visible: root.screenHasOverride
                        text: root.tr("Use global")
                        highlighted: false
                        compact: true
                        onClicked: {
                            if (root.services?.wallpaper && typeof root.services.wallpaper.clearScreen === "function")
                                root.services.wallpaper.clearScreen(root.screenNameKey, true);
                            root.perScreenMode = false;
                            root.previewDirty = false;
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 18
                        color: root.borderCol
                    }

                    PillButton {
                        text: root.tr("Any")
                        highlighted: root.orientFilter === "all"
                        compact: true
                        onClicked: { root.orientFilter = "all"; root.selectedIndex = 0; }
                    }

                    PillButton {
                        text: root.tr("Portrait")
                        highlighted: root.orientFilter === "portrait"
                        compact: true
                        onClicked: { root.orientFilter = "portrait"; root.selectedIndex = 0; }
                    }

                    PillButton {
                        text: root.tr("Landscape")
                        highlighted: root.orientFilter === "landscape"
                        compact: true
                        onClicked: { root.orientFilter = "landscape"; root.selectedIndex = 0; }
                    }
                }

                // Category pills when subfolders exist
                ListView {
                    visible: root.categories.length > 1
                    width: parent.width
                    height: 30
                    orientation: ListView.Horizontal
                    spacing: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: ScriptModel {
                        objectProp: "id"
                        values: root.categories
                    }

                    delegate: PillButton {
                        required property var modelData

                        text: String(modelData.label ?? "")
                        highlighted: root.selectedCategory === String(modelData.key ?? "")
                        compact: true
                        onClicked: {
                            root.selectedCategory = String(modelData.key ?? "");
                            root.selectedIndex = 0;
                        }
                    }
                }

                // Thumbnail grid
                ListView {
                    id: wallRowsView

                    width: parent.width
                    height: Math.max(120, parent.height - y)
                    clip: true
                    spacing: 10
                    boundsBehavior: Flickable.StopAtBounds
                    model: ScriptModel {
                        objectProp: "id"
                        values: root.gridRows
                    }

                    delegate: Row {
                        id: gridRow

                        required property var modelData

                        readonly property int cellW: Math.floor((wallRowsView.width - (root.cols - 1) * 10) / root.cols)

                        width: wallRowsView.width
                        height: 126
                        spacing: 10

                        Repeater {
                            model: ScriptModel {
                                objectProp: "id"
                                values: gridRow.modelData.items
                            }

                            Rectangle {
                                id: tile

                                required property var modelData

                                readonly property int flatIdx: Number(tile.modelData.flatIdx ?? 0)
                                readonly property bool selected: root.selectedIndex === flatIdx
                                readonly property bool activeHere: tile.modelData.path === root.activeScreenPath

                                width: gridRow.cellW
                                height: 126
                                radius: 14
                                color: root.surfCol
                                clip: true
                                border {
                                    width: tile.selected ? 2 : 1
                                    color: tile.selected ? root.accentCol : root.borderCol
                                }

                                Image {
                                    anchors {
                                        top: parent.top
                                        left: parent.left
                                        right: parent.right
                                        bottom: labelBar.top
                                        margins: 3
                                    }
                                    source: root.visible ? root.still(String(tile.modelData.path)) : ""
                                    sourceSize: Qt.size(gridRow.cellW, 96)
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: false
                                }

                                Rectangle {
                                    id: labelBar

                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        bottom: parent.bottom
                                    }
                                    height: 28
                                    color: tile.selected ? root.surfAltCol : root.surfCol

                                    Text {
                                        anchors {
                                            left: parent.left
                                            leftMargin: 10
                                            right: activeDot.left
                                            rightMargin: 6
                                            verticalCenter: parent.verticalCenter
                                        }
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        text: String(tile.modelData.baseName ?? "")
                                        font.pixelSize: 12
                                        color: root.fgCol
                                    }

                                    Rectangle {
                                        id: activeDot

                                        anchors {
                                            right: parent.right
                                            rightMargin: 10
                                            verticalCenter: parent.verticalCenter
                                        }
                                        width: tile.activeHere ? 8 : 0
                                        height: 8
                                        radius: 4
                                        visible: tile.activeHere
                                        color: root.accentCol
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (tile.selected) {
                                            root.applyAndClose();
                                        } else {
                                            root.selectedIndex = tile.flatIdx;
                                            root.previewSelected();
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    }

    component PillButton: Rectangle {
        id: btn

        property string text: ""
        property bool highlighted: false
        property bool compact: false

        signal clicked

        width: btnText.implicitWidth + (btn.compact ? 22 : 28)
        height: btn.compact ? 28 : 38
        radius: height / 2
        color: btn.highlighted ? root.accentCol : root.surfCol
        border {
            width: 1
            color: btn.highlighted ? root.accentCol : root.borderCol
        }

        Text {
            id: btnText

            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: btn.text
            font.pixelSize: btn.compact ? 12 : 13
            color: btn.highlighted ? root.accentInkCol : root.fgCol
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }
}
