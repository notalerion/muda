// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph wallpaper picker:
// visual design adapted from glyph-rice wall/Walls.qml (GPL-3.0),
// rewritten onto muda tokens, services.wallpaper, per-screen/portrait scope, and zero idle wakeups.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"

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
    property string orientFilter: "all" // "all" | "portrait" | "landscape"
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
    readonly property real uiScale: Math.max(
        0.58,
        Math.min(1.0, Math.min(root.width / (root.portraitScreen ? 860 : 1680), root.height / (root.portraitScreen ? 1360 : 980)))
    )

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
        const list = [{ id: "__all__", key: "", label: root.tr("all folders") }];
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

    readonly property var currentItem: (root.filteredEntries.length > 0)
        ? (root.filteredEntries[Math.max(0, Math.min(root.filteredEntries.length - 1, root.selectedIndex))] ?? null)
        : null

    readonly property real ringProgress: root.filteredEntries.length > 1
        ? (Math.max(0, Math.min(root.filteredEntries.length - 1, root.selectedIndex)) / (root.filteredEntries.length - 1))
        : (root.filteredEntries.length === 1 ? 1.0 : 0.0)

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
        if (target === "" || root.filteredEntries.length === 0) {
            root.selectedIndex = 0;
            return;
        }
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

    signal scrollFilmRequested(int idx)

    function stepSelection(delta: int): void {
        const n = root.filteredEntries.length;
        if (n === 0 || delta === 0)
            return;
        root.selectedIndex = Math.max(0, Math.min(n - 1, root.selectedIndex + delta));
        root.scrollFilmRequested(root.selectedIndex);
        root.previewSelected();
    }

    function pickRandom(): void {
        const wp = root.services?.wallpaper;
        if (!wp || typeof wp.setRandom !== "function")
            return;
        root.previewDirty = true;
        wp.setRandom(root.targetScreenArg, root.portraitScreen && root.perScreenMode, false);
        root.syncInitialSelection();
        if (root.filteredEntries.length > 0)
            root.scrollFilmRequested(root.selectedIndex);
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

    function resetScreenOverride(): void {
        const wp = root.services?.wallpaper;
        if (wp && typeof wp.clearScreen === "function")
            wp.clearScreen(root.screenNameKey, true);
        root.perScreenMode = false;
        root.previewDirty = false;
        root.syncInitialSelection();
    }

    function accumulateWheelSteps(currentAccum: int, delta: int): var {
        if (delta === 0)
            return { accum: currentAccum, steps: 0 };
        let nextAccum = (currentAccum !== 0 && Math.sign(delta) !== Math.sign(currentAccum))
            ? 0
            : currentAccum;
        nextAccum += delta;
        const steps = Math.trunc(nextAccum / 120);
        if (steps !== 0)
            nextAccum -= steps * 120;
        return { accum: nextAccum, steps: steps };
    }

    visible: root.committed && root.open
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-wallpaper-nothing"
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
            root.perScreenMode = root.screenHasOverride || root.portraitScreen;
            root.orientFilter = "all";
            root.syncInitialSelection();
        }
    }

    onPortraitScreenChanged: {
        if (root.visible && !root.previewDirty && root.portraitScreen)
            root.perScreenMode = true;
    }

    onFilteredEntriesChanged: {
        if (root.filteredEntries.length === 0)
            root.selectedIndex = 0;
        else if (root.selectedIndex >= root.filteredEntries.length)
            root.selectedIndex = root.filteredEntries.length - 1;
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
            id: keyRoot

            anchors.fill: parent
            focus: root.visible

            GlyphPalette {
                id: pal

                tokens: root.tokens
            }

            GlyphFonts {
                id: fonts
            }

            Component.onCompleted: {
                if (root.visible) {
                    if (root.filteredEntries.length > 0)
                        Qt.callLater(() => filmList.positionViewAtIndex(root.selectedIndex, ListView.Center));
                    keyRoot.forceActiveFocus();
                }
            }

            Connections {
                target: root

                function onScrollFilmRequested(idx: int): void {
                    filmList.positionViewAtIndex(idx, ListView.Center);
                }
            }

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                if (searchField.activeFocus && searchField.text.length > 0) {
                    searchField.clear();
                    keyRoot.forceActiveFocus();
                } else {
                    root.cancelAndClose();
                }
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.applyAndClose();
            } else if (event.key === Qt.Key_Left && !searchField.activeFocus) {
                root.stepSelection(-1);
            } else if (event.key === Qt.Key_Right && !searchField.activeFocus) {
                root.stepSelection(1);
            } else if (event.key === Qt.Key_Tab) {
                root.perScreenMode = !root.perScreenMode;
            } else if (event.key === Qt.Key_Slash && !searchField.activeFocus) {
                searchField.forceActiveFocus();
            } else if (event.key === Qt.Key_R && (event.modifiers & Qt.ControlModifier)) {
                root.pickRandom();
            } else {
                return;
            }
            event.accepted = true;
        }

        // Full-bleed preview canvas showing the selected wallpaper behind top/bottom Glyph gradients
        Rectangle {
            anchors.fill: parent
            color: pal.bg

            Image {
                anchors.fill: parent
                visible: status === Image.Ready
                source: (root.visible && root.currentItem) ? root.still(root.currentItem.path) : ""
                sourceSize: Qt.size(Math.max(1, root.effWidth), Math.max(1, root.effHeight))
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
            }

            Loader {
                anchors.fill: parent
                active: root.visible && Boolean(root.services?.wallpaper?.isFilm?.(root.currentItem?.path ?? ""))
                sourceComponent: root.services?.wallpaper?.film ?? null
                onLoaded: item.source = Qt.binding(() => root.currentItem?.path ?? "")
            }

            // Subtle dot-matrix grid when no image is loaded
            GlyphRing {
                visible: root.filteredEntries.length === 0
                anchors.centerIn: parent
                width: Math.round(220 * root.uiScale)
                height: width
                count: 44
                dotSize: 4
                value: 1.0
                onColor: pal.s3
                offColor: pal.s2
                animated: false
            }

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    if (searchField.activeFocus)
                        keyRoot.forceActiveFocus();
                }
            }

            WheelHandler {
                id: canvasWheel

                property int scrollAccum: 0

                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const raw = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                    const res = root.accumulateWheelSteps(canvasWheel.scrollAccum, raw);
                    canvasWheel.scrollAccum = res.accum;
                    if (res.steps !== 0)
                        root.stepSelection(-res.steps);
                }
            }
        }

        // Top & bottom monochrome scrim gradients for legible Doto typography over any wallpaper
        Rectangle {
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
            }
            height: Math.round(280 * root.uiScale)
            gradient: Gradient {
                GradientStop { position: 0.0; color: pal.fade(pal.bg, 0.90) }
                GradientStop { position: 1.0; color: pal.fade(pal.bg, 0.0) }
            }
        }

        Rectangle {
            anchors {
                bottom: parent.bottom
                left: parent.left
                right: parent.right
            }
            height: Math.round(360 * root.uiScale)
            gradient: Gradient {
                GradientStop { position: 0.0; color: pal.fade(pal.bg, 0.0) }
                GradientStop { position: 1.0; color: pal.fade(pal.bg, 0.94) }
            }
        }

        // Top-left: Doto index counter ("01 / 12") + current wallpaper name + orientation tag
        Column {
            id: indexBlock

            x: Math.max(24, Math.round(root.width * 0.06))
            y: Math.max(36, Math.round(root.height * 0.06))
            width: Math.max(200, root.portraitScreen ? (root.width - x * 2) : Math.round(root.width * 0.42))
            spacing: Math.round(10 * root.uiScale)

            Row {
                spacing: 8

                Rectangle {
                    visible: root.currentItem !== null && root.currentItem.path === root.activeScreenPath
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6
                    height: 6
                    radius: 3
                    color: pal.accent
                }

                GlyphLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    text: `${root.tr("wallpaper")} · ${root.screenNameKey || root.tr("screen")}${root.portraitScreen ? " · " + root.tr("portrait") : ""}`
                    px: 11
                    color: pal.grey
                }
            }

            Row {
                spacing: 8

                GlyphNum {
                    id: mainIdxNum

                    text: root.filteredEntries.length === 0
                        ? "00"
                        : String(root.selectedIndex + 1).padStart(2, "0")
                    px: Math.max(54, Math.round(112 * root.uiScale))
                    color: pal.fg
                }

                GlyphNum {
                    anchors.bottom: mainIdxNum.bottom
                    anchors.bottomMargin: Math.round(10 * root.uiScale)
                    text: "/" + String(root.filteredEntries.length).padStart(2, "0")
                    px: Math.max(24, Math.round(42 * root.uiScale))
                    color: pal.mute
                }
            }

            GlyphLabel {
                width: parent.width
                elide: Text.ElideRight
                text: root.currentItem
                    ? `${root.currentItem.baseName}${root.currentItem.category !== "" ? " · " + root.currentItem.category : ""} · ${root.currentItem.orientation}`
                    : root.tr("no matching wallpapers")
                px: 12
                color: pal.fg
            }
        }

        // Top-right (or below counter on portrait): Search pill, scope toggle (All / This screen), orientation filter, Random & Apply
        Column {
            id: controlsBlock

            readonly property int boxW: root.portraitScreen
                ? (root.width - indexBlock.x * 2)
                : Math.min(440, Math.max(300, Math.round(root.width * 0.36)))

            x: root.portraitScreen ? indexBlock.x : Math.max(24, root.width - boxW - indexBlock.x)
            y: root.portraitScreen ? (indexBlock.y + indexBlock.height + 16) : indexBlock.y
            width: boxW
            spacing: 10

            // Search pill + Random button
            Row {
                width: parent.width
                spacing: 8

                Rectangle {
                    width: parent.width - randomPill.width - 8
                    height: 40
                    radius: 20
                    color: pal.fade(pal.s1, 0.92)
                    border {
                        width: 1
                        color: searchField.activeFocus ? pal.fg : pal.s3
                    }

                    TextInput {
                        id: searchField

                        anchors {
                            fill: parent
                            leftMargin: 16
                            rightMargin: 16
                        }
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        color: pal.fg
                        selectionColor: pal.s3
                        selectedTextColor: pal.fg
                        font {
                            family: fonts.ui
                            pixelSize: 14
                        }
                        cursorDelegate: Rectangle {
                            width: 2
                            color: pal.accent
                            visible: searchField.activeFocus
                        }
                        onTextChanged: {
                            root.queryText = searchField.text;
                            root.selectedIndex = 0;
                        }

                        GlyphLabel {
                            visible: searchField.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.tr("search wallpapers (/ to focus)")
                            px: 10
                            color: pal.mute
                        }
                    }
                }

                Rectangle {
                    id: randomPill

                    width: rndLabel.implicitWidth + 24
                    height: 40
                    radius: 20
                    color: rndHover.containsMouse ? pal.s3 : pal.fade(pal.s1, 0.92)
                    border {
                        width: 1
                        color: pal.s3
                    }

                    GlyphLabel {
                        id: rndLabel

                        anchors.centerIn: parent
                        text: root.tr("random")
                        px: 10
                        color: pal.fg
                    }

                    MouseArea {
                        id: rndHover

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.pickRandom()
                    }
                }
            }

            // Target scope row: ALL SCREENS vs THIS SCREEN (+ RESET OVERRIDE when screen has one)
            Row {
                spacing: 6

                GlyphChip {
                    labelText: root.tr("all screens")
                    selected: !root.perScreenMode
                    onClicked: root.perScreenMode = false
                }

                GlyphChip {
                    labelText: root.screenNameKey !== ""
                        ? `${root.tr("only")} ${root.screenNameKey}`
                        : root.tr("this screen")
                    selected: root.perScreenMode
                    onClicked: root.perScreenMode = true
                }

                GlyphChip {
                    visible: root.screenHasOverride
                    labelText: root.tr("use global")
                    selected: false
                    onClicked: root.resetScreenOverride()
                }

                GlyphChip {
                    labelText: root.tr("move picture")
                    selected: false
                    onClicked: {
                        root.applyAndClose();
                        root.services.widgets.engine.adjusting = true;
                    }
                }
            }

            // Orientation & folder filter chips
            Row {
                spacing: 6

                GlyphChip {
                    labelText: root.tr("any ratio")
                    selected: root.orientFilter === "all"
                    onClicked: {
                        root.orientFilter = "all";
                        root.selectedIndex = 0;
                    }
                }

                GlyphChip {
                    labelText: root.tr("portrait")
                    selected: root.orientFilter === "portrait"
                    onClicked: {
                        root.orientFilter = "portrait";
                        root.selectedIndex = 0;
                    }
                }

                GlyphChip {
                    labelText: root.tr("landscape")
                    selected: root.orientFilter === "landscape"
                    onClicked: {
                        root.orientFilter = "landscape";
                        root.selectedIndex = 0;
                    }
                }
            }

            // Subfolder category chips (shown when wallpapers folder has subfolders)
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

                delegate: GlyphChip {
                    required property var modelData

                    labelText: String(modelData.label ?? "")
                    selected: root.selectedCategory === String(modelData.key ?? "")
                    onClicked: {
                        root.selectedCategory = String(modelData.key ?? "");
                        root.selectedIndex = 0;
                    }
                }
            }
        }

        // Lower filmstrip: circular thumbnails with central 60-dot progress ring & active red dot
        Item {
            id: stripArea

            readonly property int thumbD: Math.max(84, Math.round(132 * root.uiScale))
            readonly property int ringD: thumbD + 26

            anchors {
                left: parent.left
                right: parent.right
                bottom: legendRow.top
                bottomMargin: Math.max(16, Math.round(24 * root.uiScale))
            }
            height: ringD + 22

            ListView {
                id: filmList

                anchors.fill: parent
                orientation: ListView.Horizontal
                spacing: Math.max(14, Math.round(22 * root.uiScale))
                clip: true
                cacheBuffer: 420
                boundsBehavior: Flickable.StopAtBounds
                header: Item { width: Math.max(24, Math.round((stripArea.width - stripArea.ringD) / 2)); height: 1 }
                footer: Item { width: Math.max(24, Math.round((stripArea.width - stripArea.ringD) / 2)); height: 1 }
                model: ScriptModel {
                    objectProp: "id"
                    values: root.filteredEntries
                }

                delegate: Item {
                    id: thumbCell

                    required property var modelData
                    required property int index

                    readonly property bool isCurrent: root.selectedIndex === thumbCell.index
                    readonly property bool isCommittedHere: thumbCell.modelData.path === root.activeScreenPath

                    width: thumbCell.isCurrent ? stripArea.ringD : stripArea.thumbD
                    height: stripArea.height

                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Math.round((stripArea.ringD - height) / 2)
                        width: thumbCell.isCurrent ? stripArea.ringD : Math.round(stripArea.thumbD * 0.84)
                        height: width

                        Behavior on width {
                            enabled: root.visible

                            NumberAnimation {
                                duration: pal.glideMs
                                easing.type: Easing.OutQuart
                            }
                        }

                        GlyphRing {
                            visible: thumbCell.isCurrent
                            anchors.fill: parent
                            count: 48
                            dotSize: 3.5
                            value: root.ringProgress
                            onColor: pal.fg
                            offColor: pal.s3
                        }

                        Rectangle {
                            id: discClip

                            anchors.centerIn: parent
                            width: thumbCell.isCurrent ? stripArea.thumbD : parent.width
                            height: width
                            radius: width / 2
                            color: pal.s2

                            Rectangle {
                                id: thumbCircleMask

                                anchors {
                                    fill: parent
                                    margins: thumbCell.isCurrent ? 2 : 1
                                }
                                radius: width / 2
                                visible: false
                                layer.enabled: root.visible && thumbImg.status === Image.Ready
                            }

                            Image {
                                id: thumbImg

                                anchors {
                                    fill: parent
                                    margins: thumbCell.isCurrent ? 2 : 1
                                }
                                visible: false
                                source: root.visible ? root.still(String(thumbCell.modelData.path)) : ""
                                sourceSize: Qt.size(stripArea.thumbD, stripArea.thumbD)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: false
                            }

                            MultiEffect {
                                anchors.fill: thumbImg
                                visible: root.visible && thumbImg.status === Image.Ready
                                source: thumbImg
                                maskEnabled: true
                                maskSource: thumbCircleMask
                                maskThresholdMin: 0.5
                                maskSpreadAtMin: 1.0
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: "transparent"
                                border {
                                    width: thumbCell.isCurrent ? 2 : 1
                                    color: thumbCell.isCurrent ? pal.fg : pal.s3
                                }
                            }

                            GlyphNum {
                                visible: thumbImg.status !== Image.Ready
                                anchors.centerIn: parent
                                text: String(thumbCell.index + 1).padStart(2, "0")
                                px: 24
                                color: pal.fg
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (thumbCell.isCurrent) {
                                    root.applyAndClose();
                                } else {
                                    root.selectedIndex = thumbCell.index;
                                    filmList.positionViewAtIndex(thumbCell.index, ListView.Center);
                                    root.previewSelected();
                                }
                            }
                        }
                    }

                    // Active wallpaper on this screen gets the single Nothing Red dot
                    Rectangle {
                        visible: thumbCell.isCommittedHere
                        anchors {
                            horizontalCenter: parent.horizontalCenter
                            bottom: parent.bottom
                            bottomMargin: 2
                        }
                        width: 8
                        height: 8
                        radius: 4
                        color: pal.accent
                    }
                }
            }
        }

        // Bottom keybind & apply bar
        Row {
            id: legendRow

            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: Math.max(18, Math.round(28 * root.uiScale))
            }
            spacing: Math.max(14, Math.round(24 * root.uiScale))

            GlyphLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: `←→ ${root.tr("browse")}`
                px: 11
                color: pal.grey
            }

            GlyphLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: `tab ${root.tr("target")}`
                px: 11
                color: pal.grey
            }

            GlyphChip {
                labelText: `↵ ${root.tr("apply")}`
                selected: true
                onClicked: root.applyAndClose()
            }

            GlyphChip {
                labelText: `esc ${root.tr("cancel")}`
                selected: false
                onClicked: root.cancelAndClose()
            }
        }
    }
    }

    component GlyphChip: Rectangle {
        id: chip

        property string labelText: ""
        property bool selected: false

        signal clicked

        width: chipLab.implicitWidth + 22
        height: 28
        radius: 14
        color: chip.selected ? pal.fg : pal.fade(pal.s1, 0.90)
        border {
            width: 1
            color: chip.selected ? pal.fg : pal.s3
        }

        GlyphLabel {
            id: chipLab

            anchors.centerIn: parent
            text: chip.labelText
            px: 10
            color: chip.selected ? pal.ink : pal.grey
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }
}
