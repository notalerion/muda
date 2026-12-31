// SPDX-License-Identifier: GPL-3.0-or-later
// Windows 11 Personalization -> Background picker surface:
// uses shared styles/windows controls (GPL-3.0) and strict Windows 11 metrics (docs/tasks/46-strict.md):
// 8 px window radius, 46x32 flush rectangular caption close button (#C42B1C hover, 10 px 1 px-line glyph),
// 16 px FluentIcon glyphs, 4 px control radius, and 12/16 caption, 14/20 body, 20/28 subtitle typography.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/windows"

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

    readonly property int winWidth: Math.max(340, Math.min(Number(root.tokens?.width ?? 760), Math.max(340, root.width - 32)))
    readonly property int winHeight: Math.max(360, Math.min(Number(root.tokens?.height ?? 560), Math.max(360, root.height - 84)))
    readonly property int cols: Math.max(2, Math.min(4, Math.floor((root.winWidth - 52) / 168)))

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
                    isImage: e.isImage !== false,
                    offered: e.offered === true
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
                baseName: bname !== "" ? bname : "Desktop background",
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
        const list = [{ id: "__all__", key: "", label: root.tr("All photos") }];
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

    function syncTheme(): void {
        Looks.sync(root.tokens, root.services, root.bus);
    }

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    function still(path: string): string {
        return root.fileUrl(root.services?.wallpaper?.thumbOf?.(path) ?? path);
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

    WlrLayershell.namespace: "muda-proto-wallpaper-windows"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Component.onCompleted: {
        root.syncTheme();
        if (root.bus && typeof root.bus.isOpen === "function")
            root.open = Boolean(root.bus.isOpen("wallpaper", root.screenNameKey));
    }

    onTokensChanged: root.syncTheme()

    Component.onDestruction: {
        if (root.previewDirty && root.services?.wallpaper && typeof root.services.wallpaper.reset === "function")
            root.services.wallpaper.reset();
    }

    onVisibleChanged: {
        if (root.visible) {
            root.syncTheme();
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
        target: root.services?.profile ?? null

        function onModeChanged(): void {
            root.syncTheme();
        }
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
                    photoRowsList.positionViewAtIndex(rowIdx, ListView.Contain);
                }
            }

        // Click-outside dismiss plane
        MouseArea {
            anchors.fill: parent
            onClicked: root.cancelAndClose()
        }

        WRectangularShadow {
            visible: root.visible
            target: winFrame
        }

        // Windows 11 8 px rounded Mica/Acrylic dialog frame
        Rectangle {
            id: winFrame

            x: Math.round((root.width - width) / 2)
            y: Math.max(16, Math.round((root.height - 48 - height) / 2))
            width: root.winWidth
            height: root.winHeight
            radius: 8
            color: Looks.colors.bg0Base
            border {
                width: 1
                color: Looks.colors.bg0Border
            }

            MouseArea {
                anchors.fill: parent
            }

            // Strict 32 px Windows 11 title bar with 16 px app icon, 12/16 caption, and flush 46x32 close button
            Item {
                id: titleBar

                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                }
                height: 32

                Row {
                    anchors {
                        left: parent.left
                        leftMargin: 12
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 8

                    FluentIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "image"
                        implicitSize: 16
                        color: Looks.colors.fg
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: root.tr("Settings — Personalization > Background")
                        font {
                            family: Looks.font.family.ui
                            pixelSize: 12
                        }
                        lineHeight: 16
                        lineHeightMode: Text.FixedHeight
                        color: Looks.colors.subfg
                    }
                }

                // Strict Windows 11 46x32 caption close button: flush top-right, 8 px top-right radius, #C42B1C hover, 10 px 1 px-line X
                Rectangle {
                    id: captionCloseBtn

                    anchors {
                        top: parent.top
                        right: parent.right
                    }
                    width: 46
                    height: 32
                    topRightRadius: 8
                    topLeftRadius: 0
                    bottomLeftRadius: 0
                    bottomRightRadius: 0
                    color: closeMouse.pressed
                        ? "#B22719"
                        : (closeMouse.containsMouse ? "#C42B1C" : "transparent")

                    // 10x10 1 px-stroke diagonal cross glyph
                    Item {
                        anchors.centerIn: parent
                        width: 10
                        height: 10

                        readonly property color strokeCol: closeMouse.containsMouse ? "#FFFFFF" : Looks.colors.fg

                        Rectangle {
                            anchors.centerIn: parent
                            width: 13
                            height: 1
                            rotation: 45
                            color: parent.strokeCol
                        }

                        Rectangle {
                            anchors.centerIn: parent
                            width: 13
                            height: 1
                            rotation: -45
                            color: parent.strokeCol
                        }
                    }

                    MouseArea {
                        id: closeMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.cancelAndClose()
                    }
                }
            }

            // Main Personalization -> Background body
            Column {
                id: bodyCol

                anchors {
                    top: titleBar.bottom
                    topMargin: 12
                    left: parent.left
                    right: parent.right
                    bottom: footerBar.top
                    leftMargin: 24
                    rightMargin: 24
                    bottomMargin: 12
                }
                spacing: 12

                // Subtitle 20/28 + Hero preview card
                Row {
                    id: heroRow

                    width: parent.width
                    height: 84
                    spacing: 16

                    // Monitor preview frame (4 px inner screen, 8 px bezel)
                    Rectangle {
                        width: root.portraitScreen ? 56 : 132
                        height: 80
                        anchors.verticalCenter: parent.verticalCenter
                        radius: 6
                        color: Looks.colors.bg2Base
                        border {
                            width: 2
                            color: Looks.colors.bg2Border
                        }
                        clip: true

                        Image {
                            anchors {
                                fill: parent
                                margins: 2
                            }
                            source: (root.visible && root.currentItem)
                                ? root.still(root.currentItem.path)
                                : (root.visible ? root.still(root.activeScreenPath) : "")
                            sourceSize: Qt.size(132, 80)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                        }
                    }

                    Column {
                        width: parent.width - (root.portraitScreen ? 56 : 132) - 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Text {
                            textFormat: Text.PlainText
                            text: root.tr("Background")
                            font {
                                family: Looks.font.family.ui
                                pixelSize: 20
                                weight: Font.DemiBold
                            }
                            lineHeight: 28
                            lineHeightMode: Text.FixedHeight
                            color: Looks.colors.fg
                        }

                        Text {
                            width: parent.width
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            text: root.currentItem
                                ? `${root.currentItem.baseName} (${root.currentItem.orientation})`
                                : root.tr("Choose a photo for your desktop")
                            font {
                                family: Looks.font.family.ui
                                pixelSize: 14
                            }
                            lineHeight: 20
                            lineHeightMode: Text.FixedHeight
                            color: Looks.colors.fg1
                        }

                        Text {
                            width: parent.width
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            text: root.perScreenMode
                                ? `${root.tr("Target")}: ${root.screenNameKey}${root.portraitScreen ? " · " + root.tr("Rotated portrait") : ""}`
                                : root.tr("Target: All monitors")
                            font {
                                family: Looks.font.family.ui
                                pixelSize: 12
                            }
                            lineHeight: 16
                            lineHeightMode: Text.FixedHeight
                            color: Looks.colors.subfg
                        }
                    }
                }

                // WinUI3 Search box + Shuffle button (4 px control radius, 16 px FluentIcon, 14/20 body)
                Row {
                    width: parent.width
                    height: 34
                    spacing: 8

                    Rectangle {
                        width: parent.width - shuffleBtn.width - 8
                        height: 34
                        radius: 4
                        color: Looks.colors.inputBg
                        border {
                            width: 1
                            color: winSearchInput.activeFocus ? Looks.colors.accent : Looks.colors.bg2Border
                        }

                        // Bottom 2 px accent underline when focused (WinUI3 TextBox)
                        Rectangle {
                            visible: winSearchInput.activeFocus
                            anchors {
                                left: parent.left
                                right: parent.right
                                bottom: parent.bottom
                            }
                            height: 2
                            radius: 1
                            color: Looks.colors.accent
                        }

                        FluentIcon {
                            id: searchGlyph

                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "search"
                            implicitSize: 16
                            color: Looks.colors.subfg
                        }

                        TextInput {
                            id: winSearchInput

                            anchors {
                                left: searchGlyph.right
                                leftMargin: 8
                                right: parent.right
                                rightMargin: 10
                                top: parent.top
                                bottom: parent.bottom
                            }
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            color: Looks.colors.fg
                            selectionColor: Looks.colors.selection
                            selectedTextColor: Looks.colors.selectionFg
                            font {
                                family: Looks.font.family.ui
                                pixelSize: 14
                            }
                            Component.onCompleted: {
                                if (root.visible)
                                    forceActiveFocus();
                            }
                            onTextChanged: {
                                root.queryText = winSearchInput.text;
                                root.selectedIndex = 0;
                            }

                            Text {
                                visible: winSearchInput.text.length === 0
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: root.tr("Find a photo")
                                font {
                                    family: Looks.font.family.ui
                                    pixelSize: 14
                                }
                                lineHeight: 20
                                lineHeightMode: Text.FixedHeight
                                color: Looks.colors.subfg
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
                                } else if (event.key === Qt.Key_Right && (winSearchInput.text.length === 0 || winSearchInput.cursorPosition === winSearchInput.text.length)) {
                                    root.moveSelection(1);
                                } else if (event.key === Qt.Key_Left && (winSearchInput.text.length === 0 || winSearchInput.cursorPosition === 0)) {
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

                    WinControlButton {
                        id: shuffleBtn

                        height: 34
                        iconName: "arrow-sync"
                        labelText: root.tr("Random photo")
                        primary: false
                        onClicked: root.pickRandom()
                    }
                }

                // Monitor scope & orientation filter toolbar (4 px WinUI3 pills)
                Row {
                    width: parent.width
                    height: 30
                    spacing: 6

                    WinFilterTab {
                        labelText: root.tr("All monitors")
                        selected: !root.perScreenMode
                        onClicked: root.perScreenMode = false
                    }

                    WinFilterTab {
                        labelText: root.screenNameKey !== ""
                            ? `${root.tr("Only")} ${root.screenNameKey}`
                            : root.tr("This monitor")
                        selected: root.perScreenMode
                        onClicked: root.perScreenMode = true
                    }

                    WinFilterTab {
                        visible: root.screenHasOverride
                        labelText: root.tr("Reset monitor")
                        selected: false
                        onClicked: {
                            if (root.services?.wallpaper && typeof root.services.wallpaper.clearScreen === "function")
                                root.services.wallpaper.clearScreen(root.screenNameKey, true);
                            root.perScreenMode = false;
                            root.previewDirty = false;
                        }
                    }

                    WinFilterTab {
                        labelText: root.tr("Adjust position")
                        selected: false
                        onClicked: {
                            root.applyAndClose();
                            root.services.widgets.engine.adjusting = true;
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 16
                        color: Looks.colors.bgPanelSeparator
                    }

                    WinFilterTab {
                        labelText: root.tr("All ratios")
                        selected: root.orientFilter === "all"
                        onClicked: { root.orientFilter = "all"; root.selectedIndex = 0; }
                    }

                    WinFilterTab {
                        labelText: root.tr("Portrait")
                        selected: root.orientFilter === "portrait"
                        onClicked: { root.orientFilter = "portrait"; root.selectedIndex = 0; }
                    }

                    WinFilterTab {
                        labelText: root.tr("Landscape")
                        selected: root.orientFilter === "landscape"
                        onClicked: { root.orientFilter = "landscape"; root.selectedIndex = 0; }
                    }
                }

                // Subfolder tabs when available
                ListView {
                    visible: root.categories.length > 1
                    width: parent.width
                    height: 28
                    orientation: ListView.Horizontal
                    spacing: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: ScriptModel {
                        objectProp: "id"
                        values: root.categories
                    }

                    delegate: WinFilterTab {
                        required property var modelData

                        labelText: String(modelData.label ?? "")
                        selected: root.selectedCategory === String(modelData.key ?? "")
                        onClicked: {
                            root.selectedCategory = String(modelData.key ?? "");
                            root.selectedIndex = 0;
                        }
                    }
                }

                // Recent photos grid (4 px corner radius thumbnails, 2 px accent selection border)
                ListView {
                    id: photoRowsList

                    width: parent.width
                    height: Math.max(100, parent.height - y)
                    clip: true
                    spacing: 8
                    boundsBehavior: Flickable.StopAtBounds
                    model: ScriptModel {
                        objectProp: "id"
                        values: root.gridRows
                    }

                    delegate: Row {
                        id: winGridRow

                        required property var modelData

                        readonly property int cellW: Math.floor((photoRowsList.width - (root.cols - 1) * 8) / root.cols)

                        width: photoRowsList.width
                        height: 112
                        spacing: 8

                        Repeater {
                            model: ScriptModel {
                                objectProp: "id"
                                values: winGridRow.modelData.items
                            }

                            Rectangle {
                                id: winThumb

                                required property var modelData

                                readonly property int flatIdx: Number(winThumb.modelData.flatIdx ?? 0)
                                readonly property bool selected: root.selectedIndex === flatIdx
                                readonly property bool committedHere: winThumb.modelData.path === root.activeScreenPath

                                width: winGridRow.cellW
                                height: 112
                                radius: 4
                                color: thumbHover.containsMouse ? Looks.colors.bg2Hover : Looks.colors.bg1Base
                                clip: true
                                border {
                                    width: winThumb.selected ? 2 : 1
                                    color: winThumb.selected ? Looks.colors.accent : Looks.colors.bg1Border
                                }

                                Image {
                                    anchors {
                                        top: parent.top
                                        left: parent.left
                                        right: parent.right
                                        bottom: winThumbFooter.top
                                        margins: 2
                                    }
                                    source: root.visible ? root.still(String(winThumb.modelData.path)) : ""
                                    sourceSize: Qt.size(winGridRow.cellW, 84)
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: false

                                    Loader {
                                        anchors.fill: parent
                                        active: thumbHover.containsMouse && Boolean(root.services?.wallpaper?.isFilm?.(winThumb.modelData.path))
                                        sourceComponent: root.services?.wallpaper?.film ?? null
                                        onLoaded: item.source = winThumb.modelData.path
                                    }
                                }

                                // Active checkmark badge (4 px square corner badge, 16 px box)
                                Rectangle {
                                    visible: winThumb.committedHere
                                    anchors {
                                        top: parent.top
                                        right: parent.right
                                        margins: 6
                                    }
                                    width: 20
                                    height: 20
                                    radius: 4
                                    color: Looks.colors.accent

                                    FluentIcon {
                                        anchors.centerIn: parent
                                        icon: "checkmark"
                                        implicitSize: 16
                                        color: Looks.colors.accentFg
                                    }
                                }

                                Rectangle {
                                    id: winThumbFooter

                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        bottom: parent.bottom
                                    }
                                    height: 24
                                    color: Looks.colors.bg1Base

                                    Text {
                                        anchors {
                                            left: parent.left
                                            right: parent.right
                                            leftMargin: 8
                                            rightMargin: 8
                                            verticalCenter: parent.verticalCenter
                                        }
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        text: root.services?.wallpaper?.coming?.includes(winThumb.modelData.path) ? root.tr("Downloading…")
                                            : `${winThumb.modelData.offered ? "↓ " : ""}${winThumb.modelData.baseName ?? ""}`
                                        font {
                                            family: Looks.font.family.ui
                                            pixelSize: 12
                                        }
                                        lineHeight: 16
                                        lineHeightMode: Text.FixedHeight
                                        color: Looks.colors.fg
                                    }
                                }

                                MouseArea {
                                    id: thumbHover

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: {
                                        if (winThumb.selected) {
                                            root.applyAndClose();
                                        } else {
                                            root.selectedIndex = winThumb.flatIdx;
                                            root.previewSelected();
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Bottom dialog action bar (47 px Win11 footer with 4 px radius Apply & Cancel buttons)
            Rectangle {
                id: footerBar

                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }
                height: 48
                bottomLeftRadius: 8
                bottomRightRadius: 8
                topLeftRadius: 0
                topRightRadius: 0
                color: Looks.colors.bgPanelFooterBase

                Rectangle {
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                    }
                    height: 1
                    color: Looks.colors.bgPanelSeparator
                }

                Row {
                    anchors {
                        right: parent.right
                        rightMargin: 24
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 8

                    WinControlButton {
                        height: 32
                        iconName: ""
                        labelText: root.tr("Choose picture")
                        primary: true
                        onClicked: root.applyAndClose()
                    }

                    WinControlButton {
                        height: 32
                        iconName: ""
                        labelText: root.tr("Cancel")
                        primary: false
                        onClicked: root.cancelAndClose()
                    }
                }
            }
        }
    }
    }

    // Strict WinUI3 4 px rounded button (14/20 body text, 16 px FluentIcon when set)
    component WinControlButton: Rectangle {
        id: ctrlBtn

        property string iconName: ""
        property string labelText: ""
        property bool primary: false

        signal clicked

        width: Math.max(88, btnRow.implicitWidth + 24)
        radius: 4
        color: ctrlBtn.primary
            ? (btnMouse.pressed ? Looks.colors.accentActive : (btnMouse.containsMouse ? Looks.colors.accentHover : Looks.colors.accent))
            : (btnMouse.pressed ? Looks.colors.bg2Active : (btnMouse.containsMouse ? Looks.colors.bg2Hover : Looks.colors.bg2Base))
        border {
            width: 1
            color: ctrlBtn.primary ? Looks.colors.accent : Looks.colors.bg2Border
        }

        Row {
            id: btnRow

            anchors.centerIn: parent
            spacing: 6

            FluentIcon {
                visible: ctrlBtn.iconName !== ""
                anchors.verticalCenter: parent.verticalCenter
                icon: ctrlBtn.iconName
                implicitSize: 16
                color: ctrlBtn.primary ? Looks.colors.accentFg : Looks.colors.fg
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: ctrlBtn.labelText
                font {
                    family: Looks.font.family.ui
                    pixelSize: 14
                }
                lineHeight: 20
                lineHeightMode: Text.FixedHeight
                color: ctrlBtn.primary ? Looks.colors.accentFg : Looks.colors.fg
            }
        }

        MouseArea {
            id: btnMouse

            anchors.fill: parent
            hoverEnabled: true
            onClicked: ctrlBtn.clicked()
        }
    }

    // Strict WinUI3 4 px selector chip (12/16 caption text + 2 px bottom accent indicator when selected)
    component WinFilterTab: Rectangle {
        id: filterTab

        property string labelText: ""
        property bool selected: false

        signal clicked

        width: tabLabel.implicitWidth + 20
        height: 28
        radius: 4
        color: filterTab.selected
            ? Looks.colors.bg2Active
            : (tabMouse.containsMouse ? Looks.colors.bg2Hover : Looks.colors.bg1Base)
        border {
            width: 1
            color: filterTab.selected ? Looks.colors.accent : Looks.colors.bg1Border
        }

        Text {
            id: tabLabel

            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: filterTab.labelText
            font {
                family: Looks.font.family.ui
                pixelSize: 12
                weight: filterTab.selected ? Font.DemiBold : Font.Normal
            }
            lineHeight: 16
            lineHeightMode: Text.FixedHeight
            color: Looks.colors.fg
        }

        Rectangle {
            visible: filterTab.selected
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: 1
            }
            width: 16
            height: 2
            radius: 1
            color: Looks.colors.accent
        }

        MouseArea {
            id: tabMouse

            anchors.fill: parent
            hoverEnabled: true
            onClicked: filterTab.clicked()
        }
    }
}
