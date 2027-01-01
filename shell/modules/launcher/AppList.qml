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
    property string shownText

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

    function resultsForText(text: string): var {
        switch (stateForText(text)) {
        case "actions":
            return Actions.query(text);
        case "calc":
            return [0];
        case "scheme":
            return Schemes.query(text);
        default:
            return text.trim() === "" ? Apps.search(text) : root.everything(text.trim(), Apps.search(text));
        }
    }

    // Made anew only for another answer or other words, not for each file that comes in: the choice would move
    readonly property string answer: SettingsKit.services?.search?.answer ?? ""
    readonly property var sum: {
        if (root.answer === "")
            return [];
        const finder = SettingsKit.services.search;
        const words = root.displayText.trim();
        const day = finder.ratesOf(words);
        return [{
            name: root.answer,
            desc: Tr.tr("%1 · Enter copies the answer").arg(day === "" ? words : Tr.tr("Rates of %1").arg(day)),
            icon: "calculate",
            onClicked: list => {
                finder.copyAnswer();
                list.screenState.launcher = false;
            }
        }];
    }
    readonly property var pages: (SettingsKit.services?.pages?.search(root.displayText.trim()) ?? []).slice(0, 3).map(p => ({
        name: p.name,
        desc: Tr.tr("Settings"),
        icon: p.icon,
        onClicked: list => {
            list.screenState.launcher = false;
            SettingsKit.services.session.openSettings(p.page);
        }
    }))
    readonly property var otherSystems: (SettingsKit.services?.session?.findOtherSystems(root.displayText) ?? []).map(o => ({
        name: o.text,
        desc: Tr.tr("This once, then the usual start again"),
        icon: "swap_horiz",
        onClicked: list => {
            list.screenState.launcher = false;
            o.run();
        }
    }))
    readonly property var programs: SettingsKit.services?.apps ?? null
    readonly property var closed: (root.programs?.closedFor(root.displayText.trim()) ?? []).map(c => ({
        name: c.name,
        desc: c.comment,
        icon: "undo",
        onClicked: list => {
            list.screenState.launcher = false;
            root.programs.launch(c.id);
        }
    }))
    property var shownSum: []

    function everything(words: string, apps: var): var {
        const named = Find.find(apps, words, a => a.name);
        const others = apps.filter(a => !named.includes(a));
        const kinds = Find.find(others, words, a => `${a.genericName ?? ""} ${a.id}`);
        return [...root.sum, ...named, ...root.closed, ...kinds, ...root.otherSystems, ...root.pages, ...others.filter(a => !kinds.includes(a)), ...root.files];
    }

    readonly property var finder: SettingsKit.services?.search?.available ? SettingsKit.services.search : null
    // Files come after the programs: a few names, then a few that have the words inside
    readonly property var files: root.finder ? [...root.finder.names.slice(0, 8), ...root.finder.texts.slice(0, 8)] : []
    readonly property bool finding: root.finder !== null && root.screenState.launcher && root.requestedState === "apps" && root.search.text.trim() !== ""

    onFindingChanged: {
        if (root.finding)
            root.finder.begin();
        else
            SettingsKit.services?.search?.end();
    }
    Component.onDestruction: if (root.finding) root.finder?.end()

    headerPositioning: ListView.OverlayHeader
    header: Item {
        width: root.width
        height: root.finding ? picks.implicitHeight + Tokens.spacing.small : 0
        visible: root.finding
        z: 3

        // A click goes on to the next one
        Row {
            id: picks

            spacing: Tokens.spacing.small

            FilterPill {
                names: root.finder?.kindNames ?? []
                chosen: Math.max(0, (root.finder?.kinds ?? []).indexOf(root.finder?.kind ?? ""))
                onPicked: index => root.finder.kind = root.finder.kinds[index]
            }

            FilterPill {
                names: root.finder?.ageNames ?? []
                chosen: Math.max(0, (root.finder?.ages ?? []).indexOf(root.finder?.since ?? 0))
                onPicked: index => root.finder.since = root.finder.ages[index]
            }
        }
    }

    component FilterPill: StyledRect {
        id: pill

        property var names: []
        property int chosen: 0

        signal picked(index: int)

        implicitWidth: pillText.implicitWidth + Tokens.padding.medium * 2
        implicitHeight: pillText.implicitHeight + Tokens.padding.small * 2
        radius: Tokens.rounding.full
        color: pill.chosen > 0 ? Colours.palette.primary : Colours.palette.surfaceContainerHigh

        StateLayer {
            onClicked: pill.picked((pill.chosen + 1) % pill.names.length)
        }

        StyledText {
            id: pillText

            anchors.centerIn: parent
            text: Tr.tr(pill.names[pill.chosen] ?? "")
            font: Tokens.font.body.small
            color: pill.chosen > 0 ? Colours.palette.onPrimary : Colours.palette.onSurface
        }
    }

    model: ScriptModel {
        values: root.resultsForText(root.displayText)
        // Hits inside files come one after the other: the choice stays where it is
        onValuesChanged: {
            if (root.shownText !== root.displayText || root.shownSum !== root.sum)
                root.currentIndex = 0;
            root.shownText = root.displayText;
            root.shownSum = root.sum;
        }
    }

    spacing: Tokens.spacing.small
    orientation: Qt.Vertical
    implicitHeight: (Tokens.sizes.launcher.itemHeight + spacing) * Math.min(Config.launcher.maxShown, count) - spacing + (root.finding ? root.headerItem?.height ?? 0 : 0)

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

    state: screenState.launcher ? requestedState : displayState

    Component.onCompleted: displayText = search.text

    states: [
        State {
            name: "apps"

            PropertyChanges {
                root.delegate: appItem
            }
        },
        State {
            name: "actions"

            PropertyChanges {
                root.delegate: actionItem
            }
        },
        State {
            name: "calc"

            PropertyChanges {
                root.delegate: calcItem
            }
        },
        State {
            name: "scheme"

            PropertyChanges {
                root.delegate: schemeItem
            }
        }
    ]

    transitions: Transition {
        SequentialAnimation {
            ParallelAnimation {
                Anim {
                    target: root
                    property: "opacity"
                    from: 1
                    to: 0
                    duration: Tokens.anim.durations.small
                    easing: Tokens.anim.standardAccel
                }
                Anim {
                    target: root
                    property: "scale"
                    from: 1
                    to: 0.9
                    duration: Tokens.anim.durations.small
                    easing: Tokens.anim.standardAccel
                }
            }
            PropertyAction {
                target: root
                property: "delegate"
                value: null
            }
            ScriptAction {
                script: root.displayText = root.search.text
            }
            PropertyAction {
                target: root
                property: "delegate"
            }
            ParallelAnimation {
                Anim {
                    target: root
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: Tokens.anim.durations.small
                    easing: Tokens.anim.standardDecel
                }
                Anim {
                    target: root
                    property: "scale"
                    from: 0.9
                    to: 1
                    duration: Tokens.anim.durations.small
                    easing: Tokens.anim.standardDecel
                }
            }
            PropertyAction {
                targets: [root.add, root.remove]
                property: "enabled"
                value: true
            }
        }
    }

    StyledScrollBar.vertical: StyledScrollBar {
        flickable: root
    }

    add: Transition {
        enabled: !root.state

        Anim {
            type: Anim.DefaultEffects
            property: "opacity"
            from: 0
            to: 1
        }
    }

    remove: Transition {
        enabled: !root.state

        Anim {
            type: Anim.DefaultEffects
            property: "opacity"
            from: 1
            to: 0
        }
    }

    move: Transition {
        Anim {
            property: "y"
        }
        Anim {
            type: Anim.DefaultEffects
            property: "opacity"
            to: 1
        }
    }

    addDisplaced: Transition {
        Anim {
            property: "y"
            type: Anim.StandardSmall
        }
        Anim {
            type: Anim.DefaultEffects
            property: "opacity"
            to: 1
        }
    }

    displaced: Transition {
        Anim {
            property: "y"
        }
        Anim {
            type: Anim.DefaultEffects
            property: "opacity"
            to: 1
        }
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
            sourceComponent: entry.modelData?.path !== undefined ? fileEntry : typeof entry.modelData?.onClicked === "function" ? otherEntry : appEntry

            Component {
                id: otherEntry

                ActionItem {
                    modelData: entry.modelData
                    list: root
                }
            }

            Component {
                id: appEntry

                AppItem {
                    id: program

                    modelData: entry.modelData
                    screenState: root.screenState
                    onMenuAsked: (x, y) => {
                        root.currentIndex = entry.index;
                        appMenu.popup(program.modelData.id, program, x, y);
                    }
                }
            }

            Component {
                id: fileEntry

                FileItem {
                    hit: entry.modelData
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
            const typed = root.requestedState === "apps" ? root.search.text : "";
            root.finder?.ask(typed);
            SettingsKit.services?.search?.wonder(typed);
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
