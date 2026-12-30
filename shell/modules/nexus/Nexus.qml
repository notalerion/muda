pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Blobs
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus

Item {
    id: root

    property int initialPage: -1

    readonly property NexusState nState: NexusState {
        id: nState

        onClose: root.close()
    }

    Component.onCompleted: {
        const raw = root.initialPage >= 0 ? root.initialPage : SettingsKit.homePage;
        if (raw >= 0)
            nState.currentPageIdx = root.pageFor(raw);
    }

    // The style may have a page of its own in its place
    function pageFor(idx: int): int {
        const rep = SettingsKit.replacement(idx);
        return rep >= 0 ? rep : idx;
    }

    function show(idx: int): void {
        const page = root.pageFor(idx);
        if (page !== nState.currentPageIdx || nState.subPageIdxStack.length > 0)
            nState.go(page);
    }

    property color blobColour: Colours.tPalette.surfaceContainerLow
    readonly property url frameUrl: SettingsKit.componentUrl("WindowFrame")
    readonly property bool useKitFrame: frameUrl.toString() !== "" && frameLoader.status !== Loader.Error

    signal close

    implicitWidth: Math.min(Math.round(implicitHeight * Tokens.sizes.nexus.ratio), Math.round((nState.screen?.width ?? 0) * 0.9))
    implicitHeight: Math.round((nState.screen?.height ?? 0) * Tokens.sizes.nexus.heightMult)

    Behavior on blobColour {
        CAnim {}
    }

    TapHandler {
        onTapped: root.focus = true
    }

    Loader {
        id: frameLoader

        anchors.fill: parent
        active: root.frameUrl.toString() !== ""
        visible: root.useKitFrame
        source: root.frameUrl

        onLoaded: {
            if (!frameLoader.item)
                return;
            frameLoader.item.nState = root.nState;
            frameLoader.item.pages = PageRegistry.pages;
            frameLoader.item.pageContent = pagesView;
        }

        Binding {
            target: frameLoader.item
            property: "kit"
            value: SettingsKit.kit
            when: frameLoader.item !== null
        }

        Binding {
            target: frameLoader.item
            property: "tokens"
            value: SettingsKit.tokens
            when: frameLoader.item !== null
        }

        Binding {
            target: frameLoader.item
            property: "strings"
            value: SettingsKit.strings
            when: frameLoader.item !== null
        }

        Binding {
            target: frameLoader.item
            property: "userName"
            value: SettingsKit.userName
            when: frameLoader.item !== null
        }

        Binding {
            target: frameLoader.item
            property: "userAvatar"
            value: SettingsKit.userAvatar
            when: frameLoader.item !== null
        }

        Binding {
            target: frameLoader.item
            property: "appIcon"
            value: SettingsKit.appIcon
            when: frameLoader.item !== null
        }

        Connections {
            target: frameLoader.item
            ignoreUnknownSignals: true

            function onCloseRequested(): void {
                root.close();
            }

            function onPopOutRequested(): void {
                if (!root.nState.isWindow)
                    WindowFactory.create();
                root.close();
            }
        }
    }

    Loader {
        id: defaultChromeLoader

        anchors.fill: parent
        active: !root.useKitFrame
        visible: !root.useKitFrame

        sourceComponent: Item {
            id: defaultChrome

            readonly property alias pagesSlot: defaultPagesSlot

            BlobGroup {
                id: blobGroup

                smoothing: root.Tokens.rounding.medium
                color: root.blobColour
            }

            BlobInvertedRect {
                anchors.fill: parent
                group: blobGroup
                opacity: root.blobColour.a
                radius: Tokens.rounding.large

                borderLeft: navPane.width + navPane.anchors.margins * 2
                borderRight: Tokens.padding.medium
                borderTop: Tokens.padding.medium
                borderBottom: Tokens.padding.medium
            }

            BlobRect {
                id: windowBtnRect

                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: root.nState.isWindow ? 0 : Tokens.padding.extraSmall

                group: blobGroup
                opacity: root.blobColour.a
                radius: Tokens.rounding.medium

                implicitWidth: windowBtn.implicitWidth + (root.nState.isWindow ? Tokens.padding.extraSmall : Tokens.padding.small) * 2
                implicitHeight: windowBtn.implicitHeight + (root.nState.isWindow ? Tokens.padding.extraSmall : Tokens.padding.small)
            }

            IconButton {
                id: windowBtn

                anchors.centerIn: windowBtnRect
                icon: root.nState.isWindow ? "close" : "pip"
                type: IconButton.Text
                label.fill: 0
                inactiveOnColour: hovered ? root.nState.isWindow ? Colours.palette.error : Colours.palette.primary : Colours.palette.onSurfaceVariant
                stateLayer.opacity: stateLayer.activeFocus ? 1 : 0
                onClicked: {
                    if (!root.nState.isWindow)
                        WindowFactory.create();
                    root.close();
                }

                label.scale: pressed ? 0.8 : 1
                label.renderType: Text.QtRendering

                Behavior on label.scale {
                    Anim {}
                }
            }

            NavPane {
                id: navPane

                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.margins: Tokens.padding.large

                nState: root.nState
                width: Math.min(Tokens.sizes.nexus.maxNavWidth, Math.round(root.width / 3))
            }

            Item {
                id: defaultPagesSlot

                anchors.left: navPane.right
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.leftMargin: navPane.anchors.margins + anchors.margins
                anchors.margins: Tokens.padding.extraLarge
            }
        }
    }

    Pages {
        id: pagesView

        parent: (root.useKitFrame && frameLoader.item?.contentHost)
            ? frameLoader.item.contentHost
            : (defaultChromeLoader.item?.pagesSlot ?? root)
        anchors.fill: parent
        nState: root.nState
    }
}
