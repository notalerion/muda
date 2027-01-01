pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.containers
import qs.components.controls
import qs.modules.launcher.items
import qs.modules.launcher.services
import qs.modules.nexus
import qs.pieces

StyledListView {
    id: root

    required property SearchBar search
    required property ScreenState screenState

    property string displayText

    readonly property string requestedState: stateForText(search.text)
    readonly property string displayState: stateForText(displayText)
    readonly property bool showsTyped: requestedState === displayState

    function syncDisplayText(): void {
        if (screenState.launcher && requestedState === displayState)
            displayText = search.text;
    }

    function stateForText(text: string): string {
        const prefix = GlobalConfig.launcher.actionPrefix;
        if (text.startsWith(prefix)) {
            for (const action of ["calc", "scheme"])
                if (text.startsWith(`${prefix}${action} `))
                    return action;

            return "actions";
        }

        return "apps";
    }

    readonly property var rows: {
        switch (root.displayState) {
        case "actions":
            return Actions.query(root.displayText);
        case "calc":
            return [{ key: "calc" }];
        case "scheme":
            return Schemes.query(root.displayText);
        default:
            return hits.words !== "" ? hits.rows : Apps.search("").map(p => ({ key: `apps:${p.id}`, group: "apps", id: p.id, name: p.name, entry: p }));
        }
    }
    readonly property alias hits: hits

    function step(by: int): void {
        choice.step(by);
    }

    function showChosen(): void {
        root.currentIndex = choice.at;
    }

    onRowsChanged: Qt.callLater(root.showChosen)
    onDisplayTextChanged: choice.best()

    Hits {
        id: hits

        services: SettingsKit.services
        typed: root.displayState === "apps" ? root.displayText : ""
        shown: root.screenState.launcher
        order: ["sum", "named", "closed", "like", "power", "settings", "far", "files", "inside"]
        most: ({ settings: 3, files: 8, inside: 8 })
    }

    RowChoice {
        id: choice

        rows: root.rows
        onAtChanged: Qt.callLater(root.showChosen)
    }

    model: KeyedRows {
        objectProp: "key"
        rows: root.rows
    }

    spacing: Tokens.spacing.small
    orientation: Qt.Vertical
    implicitHeight: (Tokens.sizes.launcher.itemHeight + spacing) * Math.min(Config.launcher.maxShown, count) - spacing

    preferredHighlightBegin: 0
    preferredHighlightEnd: height
    highlightRangeMode: ListView.ApplyRange

    highlightFollowsCurrentItem: false
    highlight: StyledRect {
        radius: Tokens.rounding.large
        color: Colours.palette.onSurface
        opacity: 0.08

        y: root.currentItem?.y ?? 0
        implicitWidth: root.width
        implicitHeight: root.currentItem?.implicitHeight ?? 0

        Behavior on y {
            Anim {}
        }
    }

    readonly property var delegates: ({ apps: appItem, actions: actionItem, calc: calcItem, scheme: schemeItem })
    readonly property string wantedState: screenState.launcher ? requestedState : displayState
    property bool switched: false

    function show(): void {
        root.delegate = null;
        root.displayText = root.search.text;
        root.delegate = root.delegates[root.displayState];
    }

    Component.onCompleted: show()
    onWantedStateChanged: {
        if (wantedState !== displayState)
            change.restart();
    }

    SequentialAnimation {
        id: change

        Turn {
            from: 1
            to: 0
            easing: Tokens.anim.standardAccel
        }
        ScriptAction {
            script: {
                root.show();
                root.switched = true;
            }
        }
        Turn {
            from: 0
            to: 1
            easing: Tokens.anim.standardDecel
        }
    }

    component Turn: ParallelAnimation {
        id: turn

        required property real from
        required property real to
        required property var easing

        Anim {
            target: root
            property: "opacity"
            from: turn.from
            to: turn.to
            duration: Tokens.anim.durations.small
            easing: turn.easing
        }
        Anim {
            target: root
            property: "scale"
            from: 0.9 + 0.1 * turn.from
            to: 0.9 + 0.1 * turn.to
            duration: Tokens.anim.durations.small
            easing: turn.easing
        }
    }

    component Slide: Transition {
        id: slide

        property int type: Anim.DefaultSpatial

        Anim {
            property: "y"
            type: slide.type
        }
        Anim {
            type: Anim.DefaultEffects
            property: "opacity"
            to: 1
        }
    }

    StyledScrollBar.vertical: StyledScrollBar {
        flickable: root
    }

    add: Transition {
        enabled: root.switched

        Anim {
            type: Anim.DefaultEffects
            property: "opacity"
            from: 0
            to: 1
        }
    }

    remove: Transition {
        enabled: root.switched

        Anim {
            type: Anim.DefaultEffects
            property: "opacity"
            from: 1
            to: 0
        }
    }

    move: Slide {}
    displaced: Slide {}
    addDisplaced: Slide {
        type: Anim.StandardSmall
    }

    function openMenu(): void {
        const program = root.currentItem?.item as AppItem;
        if (program)
            appMenu.popup(program.modelData.id, program, program.width / 2, program.height / 2);
    }

    AppMenu {
        id: appMenu

        parent: root
        search: root.search
        screenState: root.screenState
    }

    Component {
        id: appItem

        Loader {
            id: entry

            required property var modelData
            required property int index

            function launch(): void {
                entry.item?.launch();
            }

            anchors.left: parent?.left
            anchors.right: parent?.right
            sourceComponent: entry.modelData?.file ? fileEntry : entry.modelData?.group === "apps" && entry.modelData.near !== "closed" ? appEntry : otherEntry

            Component {
                id: otherEntry

                LauncherRow {
                    name.text: entry.modelData?.name ?? ""
                    desc: entry.modelData?.group === "settings" ? Tr.tr("Settings") : entry.modelData?.note ?? ""
                    onStarted: {
                        const row = entry.modelData;
                        root.screenState.launcher = false;
                        row.run();
                    }

                    RowSign {
                        text: ({ sum: "calculate", power: "swap_horiz", apps: "undo" })[entry.modelData?.group] ?? entry.modelData?.icon ?? ""
                    }
                }
            }

            Component {
                id: appEntry

                AppItem {
                    id: program

                    modelData: entry.modelData
                    screenState: root.screenState
                    onMenuAsked: (x, y) => {
                        choice.choose(entry.index);
                        appMenu.popup(program.modelData.id, program, x, y);
                    }
                }
            }

            Component {
                id: fileEntry

                FileItem {
                    modelData: entry.modelData
                    screenState: root.screenState
                }
            }
        }
    }

    Component {
        id: actionItem

        ActionItem {
            list: root
        }
    }

    Component {
        id: calcItem

        CalcItem {
            list: root
        }
    }

    Component {
        id: schemeItem

        SchemeItem {
            list: root
        }
    }

    Connections {
        function onTextChanged() {
            root.syncDisplayText();
        }

        target: root.search
    }

    Connections {
        function onLauncherChanged() {
            root.syncDisplayText();
        }

        target: root.screenState
    }
}
