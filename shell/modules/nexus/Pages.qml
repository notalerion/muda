import QtQuick
import Caelestia.Config
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

Item {
    id: root

    required property NexusState nState

    property int lastPageIdx: nState.currentPageIdx
    property int animOff
    property Item currentItem

    property int loadTurn
    property string sharedUrl // of the page that is open; "" when it is not one for all styles
    property var ownAndParentNames: []

    function namesOf(idx: int): var {
        const table = SettingsKit.kit?.table;
        const found = [];
        for (let page = table?.page(idx); page; page = table.page(page.parent ?? -1))
            found.push(page.name);
        return found;
    }

    function pageAfterStyle(): int {
        const known = root.ownAndParentNames.map(name => WindowFactory.findPage(name)).find(idx => idx >= 0);
        return known ?? Math.max(0, SettingsKit.homePage);
    }

    function loadPage(idx: int): void {
        const own = SettingsKit.replacement(idx);
        if (own >= 0) {
            // Not from inside the change that brought us here
            Qt.callLater(() => {
                if (root.nState.currentPageIdx === idx)
                    root.nState.currentPageIdx = own;
            });
            return;
        }
        const turn = ++loadTurn;
        let at = Window.activeFocusItem;
        while (at && at !== container)
            at = at.parent;
        nState.intoPage = Boolean(at);
        if (currentItem)
            currentItem.destroy();
        currentItem = null;

        sharedUrl = SettingsKit.sharedUrl(idx);
        ownAndParentNames = root.namesOf(idx);
        const comp = sharedUrl ? sharedPageComp : SettingsKit.pageUrl(idx) ? kitPageComp : placeholderComp;
        const incubator = comp.incubateObject(container, {
            nState
        }, Component.Asynchronous);

        const attach = () => {
            // Something else was asked for while this one was loading
            if (turn !== root.loadTurn) {
                incubator.object.destroy();
                return;
            }
            incubator.object.anchors.fill = container;
            currentItem = incubator.object;
            if (nState.intoPage && comp !== kitPageComp)
                currentItem.nextItemInFocusChain(true)?.forceActiveFocus(Qt.TabFocusReason);
        };

        if (incubator.status === Component.Ready)
            attach();
        else
            incubator.onStatusChanged = status => {
                if (status === Component.Ready)
                    attach();
            };
    }

    function loadFirstPage(): void {
        if (!root.currentItem && root.loadTurn === 0 && !switchAnim.running)
            root.loadPage(root.nState.currentPageIdx);
    }

    Component.onCompleted: Qt.callLater(root.loadFirstPage)

    Item {
        id: container

        objectName: "PageContainer"
        anchors.fill: parent
        transform: Translate {
            id: pageTranslate

            y: 0
        }
    }

    Component {
        id: kitPageComp

        KitPage {}
    }

    Component {
        id: sharedPageComp

        StackPage {
            firstPage: root.sharedUrl
        }
    }

    Component {
        id: placeholderComp

        PagePlaceholder {}
    }

    // A page of a style is gone with the style
    Connections {
        function onKitChanged(): void {
            if (root.nState.currentPageIdx >= SettingsKit.firstKitPage && !SettingsKit.pageUrl(root.nState.currentPageIdx))
                root.nState.currentPageIdx = root.pageAfterStyle();
            else if (SettingsKit.replacement(root.nState.currentPageIdx) >= 0)
                root.nState.currentPageIdx = SettingsKit.replacement(root.nState.currentPageIdx);
            else if (root.currentItem && SettingsKit.sharedUrl(root.nState.currentPageIdx) !== root.sharedUrl)
                root.loadPage(root.nState.currentPageIdx);
        }

        target: SettingsKit
    }

    Connections {
        function onCurrentPageIdxChanged(): void {
            if (root.loadTurn === 0) {
                root.lastPageIdx = root.nState.currentPageIdx;
                return;
            }
            switchAnim.complete();
            root.animOff = root.Tokens.padding.extraLarge * (root.nState.currentPageIdx > root.lastPageIdx ? 1 : -1);
            switchAnim.start();
            root.lastPageIdx = root.nState.currentPageIdx;
        }

        target: root.nState
    }

    SequentialAnimation {
        id: switchAnim

        Anim {
            target: container
            property: "opacity"
            to: 0
            type: Anim.DefaultEffects
        }
        ScriptAction {
            script: root.loadPage(root.nState.currentPageIdx)
        }
        PropertyAction {
            target: pageTranslate
            property: "y"
            value: root.animOff
        }
        ParallelAnimation {
            Anim {
                target: container
                property: "opacity"
                from: 0
                to: 1
                type: Anim.SlowEffects
            }
            Anim {
                target: pageTranslate
                property: "y"
                to: 0
                type: Anim.SlowEffects
            }
        }
    }
}
