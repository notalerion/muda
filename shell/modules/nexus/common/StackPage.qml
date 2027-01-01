import QtQuick
import QtQuick.Controls
import Caelestia.Config
import qs.components
import qs.modules.nexus

StackView {
    id: root

    required property NexusState nState
    property url firstPage
    readonly property int animMovement: Tokens.padding.extraExtraLarge * 2

    function whole(page: url): Component {
        const component = Qt.createComponent(page);
        if (component.status !== Component.Error)
            return component;
        const cause = component.errorString().trim().split("\n").pop();
        console.warn(logCat, cause);
        return failedPage;
    }

    property bool opening: false
    property bool closedItself: false

    function openSubPage(idx: var, immediate: bool): void {
        const page = idx === 0 ? root.firstPage : typeof idx === "string" ? Qt.resolvedUrl(`../pages/${idx}`) : "";
        if (page) {
            // The first one has nothing to go back to, also when it is a sub-page elsewhere
            root.opening = true;
            push(root.whole(page), {
                nState,
                isSubPage: idx !== 0
            }, immediate ? StackView.Immediate : StackView.PushTransition);
            root.opening = false;
            if (root.closedItself && root.depth > 1)
                root.pop(StackView.Immediate);
            root.closedItself = false;
        } else {
            console.warn(logCat, "Attempted to open invalid sub-page index", idx);
            nState.closeSubPage();
        }
    }

    readonly property Component failedPage: Component {
        PageFailed {}
    }

    function rowWithKeys(): Item {
        const at = root.activeFocus ? root.Window.activeFocusItem : null;
        return at?.activeFocusOnTab ? at : null;
    }

    // Where the keyboard was on the pages below
    property var backs: []

    clip: busy

    Component.onCompleted: {
        openSubPage(0, true);
        for (const page of nState.subPageIdxStack)
            openSubPage(page, true);
    }

    component Enter: Transition {
        id: enter

        required property real start

        SequentialAnimation {
            PropertyAction {
                property: "opacity"
                value: 0
            }
            PauseAnimation {
                duration: Tokens.anim.durations.expressiveDefaultEffects
            }
            ParallelAnimation {
                Anim {
                    property: "opacity"
                    to: 1
                    type: Anim.SlowEffects
                }
                Anim {
                    property: "x"
                    from: enter.start
                    to: 0
                    type: Anim.SlowEffects
                }
            }
        }
    }

    component Exit: Transition {
        Anim {
            property: "opacity"
            to: 0
            type: Anim.DefaultEffects
        }
    }

    pushEnter: Enter {
        start: root.animMovement
    }
    pushExit: Exit {}
    popEnter: Enter {
        start: -root.animMovement
    }
    popExit: Exit {}

    LoggingCategory {
        id: logCat

        name: "caelestia.nexus"
        defaultLogLevel: LoggingCategory.Info
    }

    Connections {
        function onSubPageOpened(idx: var): void {
            const keys = root.rowWithKeys();
            root.backs.push(keys);
            root.openSubPage(idx, false);
            if (root.currentItem.firstField)
                root.currentItem.firstField.takeKeys();
            else if (keys)
                (root.currentItem.nextItemInFocusChain(true) ?? root.currentItem).forceActiveFocus(Qt.TabFocusReason);
        }

        function onSubPageClosed(): void {
            if (root.opening) {
                root.closedItself = true;
                root.backs.pop();
                return;
            }
            if (root.depth < root.nState.subPageIdxStack.length) {
                console.log(logCat, "Attempted to close page while depth < stack depth. Ignoring.");
                return;
            }
            const hadKeys = root.activeFocus;
            const below = root.backs.pop();
            const back = root.rowWithKeys() ? below : null;
            root.pop();
            if (hadKeys)
                (back ?? root.currentItem).forceActiveFocus(back ? Qt.TabFocusReason : Qt.OtherFocusReason);
        }

        target: root.nState
    }
}
