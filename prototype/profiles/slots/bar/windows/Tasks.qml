// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/tasks/Tasks.qml), GPL-3.0.
// The app buttons. Each has a computed place, so they slide when one comes, goes or is dragged.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.pieces
import "../../../styles/windows"

MouseArea {
    id: root

    required property var services
    property string screenName: ""
    property bool barAtBottom: true
    property bool mainBar: true
    property real maxAvailableWidth: 600
    readonly property bool busy: previewPopup.visible || root.dragKey !== "" || root.draggedButton !== null

    signal appClicked()

    readonly property var options: root.services.taskbar ?? null
    // With one taskbar there is nothing to divide
    readonly property string appsOn: Quickshell.screens.length > 1 && root.options?.get("allScreens") ? root.options.get("appsOn") : "all"
    readonly property bool currentOnly: root.services.multitasking?.get("taskbarWindows") === "current"
    readonly property bool showPins: root.mainBar || root.appsOn === "all"
    readonly property var windows: (root.services.wm.toplevels ?? []).filter(t => t && (root.appsOn === "all"
            || (root.appsOn === "main" && root.mainBar) || (t.monitor ? t.monitor === root.screenName : root.mainBar))
        && (!root.currentOnly || t.workspaceId === (root.services.wm.activeWorkspaceFor?.(t.monitor) ?? t.workspaceId)))

    readonly property int gap: root.options?.get("spacing") ?? 0
    // Width of a button, as AppButton works it out
    readonly property int cell: Math.max(40, root.height - 4, Math.min(root.height - 12, root.options?.get("iconSize") ?? 24) + 16)
    readonly property int wideCell: 160
    readonly property string combine: root.options?.get(root.mainBar ? "combine" : "combineOther") ?? "always"

    property bool labels: false
    property var groupEntries: []
    property var buttons: []
    property var shown: []
    property var hiddenOnes: []
    property var places: ({})
    property string shownSignature: ""
    property string hiddenSignature: ""

    property var entryPool: ({})
    property var toplevelSignatures: ({})
    property var metaByKeyCache: ({})
    property var metaEntriesRef: null
    property int metaIdentityRev: -1

    property string dragKey: ""
    property real dragX: 0
    property var dragOrder: []
    property bool settled: false
    property Item draggedButton: null

    component TaskEntry: QtObject {
        property string key: ""
        property string appId: ""
        property string group: ""
        property string displayName: ""
        property string iconName: ""
        property string label: ""
        property bool pinned: false
        property var toplevels: []
        property int windowCount: 0
        property int minimizedCount: 0
        property bool active: false
    }

    Component {
        id: entryComp

        TaskEntry {}
    }

    function ensureMetaCache(): var {
        const apps = root.services.apps;
        const entries = apps.entries ?? [];
        const rev = Number(apps.identityRevision ?? 0);
        if (entries !== root.metaEntriesRef || rev !== root.metaIdentityRev) {
            const next = ({});
            for (const e of entries) {
                if (e?.id)
                    next[String(e.id).toLowerCase()] = e;
            }
            root.metaByKeyCache = next;
            root.metaEntriesRef = entries;
            root.metaIdentityRev = rev;
        }
        return root.metaByKeyCache;
    }

    function upsertEntry(d: var): TaskEntry {
        let entry = root.entryPool[d.key] as TaskEntry;
        if (!entry) {
            entry = entryComp.createObject(root) as TaskEntry;
            root.entryPool[d.key] = entry;
        }
        if (entry.key !== d.key)
            entry.key = d.key;
        if (entry.appId !== d.appId)
            entry.appId = d.appId;
        if (entry.group !== d.group)
            entry.group = d.group;
        if (entry.displayName !== d.displayName)
            entry.displayName = d.displayName;
        if (entry.iconName !== d.iconName)
            entry.iconName = d.iconName;
        if (entry.label !== d.label)
            entry.label = d.label;
        if (entry.pinned !== d.pinned)
            entry.pinned = d.pinned;
        if (entry.windowCount !== d.windowCount)
            entry.windowCount = d.windowCount;
        if (entry.minimizedCount !== d.minimizedCount)
            entry.minimizedCount = d.minimizedCount;
        if (entry.active !== d.active)
            entry.active = d.active;

        let sig = "";
        for (let i = 0; i < d.toplevels.length; i++) {
            const t = d.toplevels[i];
            sig += `${t.address}|${t.isMinimized ? 1 : 0}|${t.activated ? 1 : 0}|${t.title ?? ""}|${t.appId ?? ""}\t`;
        }
        if (root.toplevelSignatures[d.key] !== sig) {
            root.toplevelSignatures[d.key] = sig;
            entry.toplevels = d.toplevels;
        }
        return entry;
    }

    function syncEntries(): void {
        const apps = root.services.apps;
        const metaByKey = root.ensureMetaCache();
        const map = ({});
        const list = [];

        function ensureDesc(rawId, pinned) {
            const own = String(rawId ?? "").trim();
            if (own === "")
                return null;
            const id = metaByKey[own.toLowerCase()] ? own : apps.desktopId?.(own) || own;
            const key = id.toLowerCase();
            if (!map[key]) {
                const meta = metaByKey[key];
                const resolvedId = meta ? String(meta.id) : id;
                map[key] = {
                    key: key,
                    appId: resolvedId,
                    group: key,
                    displayName: Looks.appName(resolvedId, meta?.name ? String(meta.name) : StringUtils.toTitleCase(own)),
                    iconName: apps.iconFor(own) || resolvedId,
                    label: "",
                    pinned: false,
                    toplevels: [],
                    windowCount: 0,
                    minimizedCount: 0,
                    active: false
                };
                list.push(map[key]);
            }
            if (pinned)
                map[key].pinned = true;
            return map[key];
        }

        const pins = apps.pinnedBar ?? [];
        const pinLowers = pins.map(p => String(p).toLowerCase());
        if (root.showPins)
            pins.forEach(id => ensureDesc(id, true));

        const wins = root.windows;
        for (let i = 0; i < wins.length; i++) {
            const t = wins[i];
            const desc = ensureDesc(t.appId || t.title || t.address, pinLowers.includes(String(t.appId).toLowerCase()));
            if (!desc)
                continue;
            desc.toplevels.push(t);
            desc.windowCount += 1;
            if (t.isMinimized)
                desc.minimizedCount += 1;
            if (t.activated)
                desc.active = true;
        }

        const order = root.options?.order ?? [];
        const place = e => {
            const at = order.indexOf(e.key);
            return at < 0 ? 1e6 : at;
        };
        const sortedGroups = list.map((e, i) => [e, place(e), i]).sort((a, b) => a[1] - b[1] || a[2] - b[2]).map(x => x[0]);

        let useLabels = false;
        let separateDescs = null;
        if (root.combine !== "always") {
            let separateCount = 0;
            for (let i = 0; i < sortedGroups.length; i++)
                separateCount += Math.max(1, sortedGroups[i].toplevels.length);
            useLabels = root.combine === "never" || (root.combine === "full" && separateCount * root.wideCell <= root.maxAvailableWidth);
            if (useLabels) {
                separateDescs = [];
                for (let i = 0; i < sortedGroups.length; i++) {
                    const g = sortedGroups[i];
                    if (g.toplevels.length === 0) {
                        separateDescs.push(g);
                    } else {
                        for (let j = 0; j < g.toplevels.length; j++) {
                            const t = g.toplevels[j];
                            separateDescs.push({
                                key: `${g.key}@${t.address}`,
                                appId: g.appId,
                                group: g.key,
                                displayName: g.displayName,
                                iconName: g.iconName,
                                label: String(apps.formatTitle?.(t.appId, t.title) || t.title || g.displayName),
                                pinned: g.pinned,
                                toplevels: [t],
                                windowCount: 1,
                                minimizedCount: t.isMinimized ? 1 : 0,
                                active: Boolean(t.activated)
                            });
                        }
                    }
                }
            }
        }
        if (root.labels !== useLabels)
            root.labels = useLabels;

        const liveKeys = ({});
        const nextGroupEntries = new Array(sortedGroups.length);
        for (let i = 0; i < sortedGroups.length; i++) {
            liveKeys[sortedGroups[i].key] = true;
            nextGroupEntries[i] = root.upsertEntry(sortedGroups[i]);
        }

        let nextButtons;
        if (useLabels && separateDescs) {
            nextButtons = new Array(separateDescs.length);
            for (let i = 0; i < separateDescs.length; i++) {
                liveKeys[separateDescs[i].key] = true;
                nextButtons[i] = root.upsertEntry(separateDescs[i]);
            }
        } else {
            nextButtons = nextGroupEntries;
        }

        if (root.dragOrder.length > 0)
            nextButtons = [...nextButtons].sort((a, b) => root.dragOrder.indexOf(a.key) - root.dragOrder.indexOf(b.key));

        const poolKeys = Object.keys(root.entryPool);
        for (let i = 0; i < poolKeys.length; i++) {
            const k = poolKeys[i];
            if (!liveKeys[k]) {
                const dead = root.entryPool[k];
                delete root.entryPool[k];
                delete root.toplevelSignatures[k];
                dead?.destroy();
            }
        }

        let fitCount = nextButtons.length;
        if (root.widthOf(nextButtons) > root.maxAvailableWidth) {
            let room = root.maxAvailableWidth - root.cell - root.gap;
            let n = 0;
            while (n < nextButtons.length && (room -= (root.widthOf([nextButtons[n]]) + root.gap)) >= 0)
                n++;
            fitCount = n;
        }

        const nextShown = nextButtons.slice(0, fitCount);
        const nextHidden = nextButtons.slice(fitCount);
        const nextShownSig = nextShown.map(b => `${b.key}:${b.label !== "" ? 1 : 0}`).join("\n") + `|${root.cell}|${root.gap}`;
        const nextHiddenSig = nextHidden.map(b => `${b.key}:${b.label !== "" ? 1 : 0}`).join("\n");

        if (root.groupEntries.length !== nextGroupEntries.length || root.groupEntries.some((e, i) => e !== nextGroupEntries[i]))
            root.groupEntries = nextGroupEntries;
        if (root.buttons.length !== nextButtons.length || root.buttons.some((e, i) => e !== nextButtons[i]))
            root.buttons = nextButtons;

        if (nextShownSig !== root.shownSignature) {
            root.shownSignature = nextShownSig;
            const outPlaces = ({});
            let x = 0;
            for (let i = 0; i < nextShown.length; i++) {
                const b = nextShown[i];
                outPlaces[b.key] = x;
                x += root.widthOf([b]) + root.gap;
            }
            root.places = outPlaces;
            root.shown = nextShown;
        }

        if (nextHiddenSig !== root.hiddenSignature) {
            root.hiddenSignature = nextHiddenSig;
            root.hiddenOnes = nextHidden;
        }
    }

    onWindowsChanged: root.syncEntries()
    onShowPinsChanged: root.syncEntries()
    onCombineChanged: root.syncEntries()
    onCellChanged: root.syncEntries()
    onGapChanged: root.syncEntries()
    onMaxAvailableWidthChanged: root.syncEntries()
    onDragOrderChanged: root.syncEntries()
    Component.onCompleted: root.syncEntries()

    Connections {
        target: root.services.apps
        ignoreUnknownSignals: true

        function onPinnedBarChanged(): void {
            root.syncEntries();
        }
        function onEntriesChanged(): void {
            root.syncEntries();
        }
        function onIdentityRevisionChanged(): void {
            root.syncEntries();
        }
    }

    Connections {
        target: root.options
        ignoreUnknownSignals: true

        function onOrderChanged(): void {
            root.syncEntries();
        }
    }

    function widthOf(list: var): real {
        return list.reduce((sum, b) => sum + (b.label ? root.wideCell : root.cell), Math.max(0, list.length - 1) * root.gap);
    }

    function carry(key: string, x: real): void {
        const own = root.shown.find(b => b.key === key);
        if (!own)
            return;
        root.dragKey = key;
        root.dragX = Math.max(0, Math.min(x, root.widthOf(root.shown) - root.widthOf([own])));
        const others = root.shown.filter(b => b.key !== key);
        let at = 0;
        let left = 0;
        for (const b of others) {
            const w = root.widthOf([b]) + root.gap;
            if (left + w / 2 < root.dragX)
                at++;
            left += w;
        }
        others.splice(at, 0, own);
        root.dragOrder = others.concat(root.hiddenOnes).map(b => b.key);
    }

    function drop(): void {
        const keys = root.buttons.map(b => b.group ?? b.key).filter((k, i, all) => all.indexOf(k) === i);
        root.dragKey = "";
        root.dragOrder = [];
        // Apps that only another screen shows keep their place
        if (root.options)
            root.options.order = keys.concat((root.options.order ?? []).filter(k => !keys.includes(k)));
        const rank = id => {
            const at = keys.findIndex(k => k === String(id).toLowerCase());
            return at < 0 ? 1e6 : at;
        };
        const pins = [...(root.services.apps.pinnedBar ?? [])];
        const sorted = pins.map((p, i) => [p, rank(p), i]).sort((a, b) => a[1] - b[1] || a[2] - b[2]).map(x => x[0]);
        if (sorted.join("\n") !== pins.join("\n"))
            root.services.apps.setBarPins(sorted);
    }

    Layout.fillHeight: true
    implicitWidth: root.widthOf(root.shown) + (root.hiddenOnes.length > 0 ? root.gap + root.cell : 0)
    hoverEnabled: true
    acceptedButtons: Qt.NoButton

    Behavior on implicitWidth {
        enabled: root.settled
        animation: Looks.transition.move.createObject(this)
    }

    // The first buttons are simply there; later ones come in
    Timer {
        running: true
        interval: 1500
        onTriggered: root.settled = true
    }


    ButtonPlaces {
        wm: root.services.wm
        screenName: root.screenName
        origin: Qt.point(0, root.barAtBottom ? (root.QsWindow.window?.screen?.height ?? 0) - (root.QsWindow.window?.height ?? 0) : 0)
        movedBy: [root.windows, root.places, root.x, root.width]
        buttons: () => root.shown.map((b, i) => ({ item: taskButtons.itemAt(i), windows: b.toplevels }))
    }

    // Win + T / Win + B: the button chosen with the keyboard, -1 for none
    property int keyAt: -1

    function keyButtons(): var {
        return root.shown.map((b, i) => taskButtons.itemAt(i)).filter(Boolean);
    }

    function startKeys(): bool {
        root.keyAt = root.keyButtons().length > 0 ? 0 : -1;
        return root.keyAt >= 0;
    }

    function moveKey(by: int): void {
        const n = root.keyButtons().length;
        if (n > 0)
            root.keyAt = (root.keyAt + by + n) % n;
    }

    function endKeys(): void {
        root.keyAt = -1;
    }

    function press(at: int): void {
        root.keyButtons()[at]?.clicked();
    }

    Rectangle {
        readonly property Item over: root.keyAt < 0 ? null : root.keyButtons()[root.keyAt] ?? null

        
        visible: over !== null
        x: (over?.x ?? 0) + 1
        y: 4
        width: (over?.width ?? 0) - 2
        height: root.height - 8
        z: 5
        color: "transparent"
        radius: Looks.radius.medium
        border.width: 2
        border.color: Looks.colors.fg
    }

    Repeater {
        id: taskButtons

        model: ScriptModel {
            objectProp: "key"
            values: root.shown
        }

        TaskAppButton {
            id: taskBtn

            required property var modelData
            readonly property bool held: root.dragKey === taskBtn.modelData.key
            property bool placed: false

            height: root.height
            x: taskBtn.held ? root.dragX : (root.places[taskBtn.modelData.key] ?? 0)
            z: taskBtn.held ? 1 : 0
            appEntry: taskBtn.modelData
            services: root.services
            barAtBottom: root.barAtBottom
            draggable: !root.options?.get("locked")

            onDragMoved: (x, y) => {
                previewPopup.close();
                root.carry(taskBtn.modelData.key, x - taskBtn.grabX);
            }
            onDropped: root.drop()
            onClicked: root.appClicked()
            onHoverPreviewRequested: previewPopup.show(taskBtn.appEntry, taskBtn)
            onDraggedChanged: {
                if (taskBtn.dragged) {
                    root.draggedButton = taskBtn;
                    if (previewPopup.anchorItem !== taskBtn)
                        previewPopup.close();
                } else if (root.draggedButton === taskBtn)
                    root.draggedButton = null;
            }
            onHoverPreviewDismissed: previewPopup.close()
            // Once a preview is open, the next app shows its own at once
            onHoveredChanged: {
                if (!taskBtn.hovered || !previewPopup.visible)
                    return;
                if (taskBtn.hasWindows)
                    previewPopup.show(taskBtn.appEntry, taskBtn);
                else
                    previewPopup.close();
            }

            Component.onCompleted: {
                if (root.settled)
                    comeIn.start();
                Qt.callLater(() => taskBtn.placed = true);
            }

            NumberAnimation {
                id: comeIn

                target: taskBtn
                properties: "opacity,scale"
                from: 0
                to: 1
                duration: 200
                easing.type: Easing.OutCubic
            }

            Behavior on x {
                enabled: taskBtn.placed && !taskBtn.held
                NumberAnimation {
                    duration: 200
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0, 0, 0, 1, 1, 1]
                }
            }
        }
    }

    AppButton {
        id: moreButton

        visible: root.hiddenOnes.length > 0
        x: root.widthOf(root.shown) + root.gap
        height: root.height
        iconName: ""
        checked: morePopup.active
        onClicked: morePopup.toggle()

        FluentIcon {
            anchors.centerIn: parent
            implicitSize: 16
            genuine: true
            icon: "more"
            color: moreButton.fg
        }

        BarToolTip {
            barAtBottom: root.barAtBottom
            text: root.services.i18n.tr("Show more apps")
            extraVisibleCondition: moreButton.shouldShowTooltip && !morePopup.active
        }

        BarPopup {
            id: morePopup

            anchorItem: moreButton
            barAtBottom: root.barAtBottom

            contentItem: Grid {
                anchors.centerIn: parent
                columns: Math.min(root.labels ? 1 : 5, Math.max(1, root.hiddenOnes.length))

                Repeater {
                    model: ScriptModel {
                        objectProp: "key"
                        values: morePopup.active ? root.hiddenOnes : []
                    }

                    TaskAppButton {
                        id: hiddenBtn

                        required property var modelData

                        height: 48
                        nested: true
                        appEntry: hiddenBtn.modelData
                        services: root.services
                        barAtBottom: root.barAtBottom
                        onClicked: {
                            root.appClicked();
                            // More windows than one: their previews open over the button of the flyout
                            if (hiddenBtn.toplevels.length < 2)
                                morePopup.close();
                        }
                        onHoverPreviewRequested: previewPopup.show(hiddenBtn.appEntry, moreButton)
                        onHoverPreviewDismissed: previewPopup.close()
                    }
                }
            }
        }
    }

    TaskPreview {
        id: previewPopup

        services: root.services
        barAtBottom: root.barAtBottom
        tasksHovered: root.containsMouse || root.draggedButton !== null
        allTaskEntries: previewPopup.visible ? root.groupEntries : []
    }
}
