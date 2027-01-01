pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.components.containers
import qs.components.controls
import qs.modules.nexus
import qs.pieces

ColumnLayout {
    id: root

    required property string title
    required property NexusState nState
    property bool isSubPage
    property var reads: null
    property TextFieldRow firstField: null
    readonly property int maxContentW: SettingsKit.active ? SettingsKit.numberValue("maxContentWidth", Tokens.sizes.nexus.maxContentWidth) : Tokens.sizes.nexus.maxContentWidth
    readonly property int cappedWidth: Math.min(root.maxContentW, root.useKitHeader ? flickable.width : width)
    readonly property alias flickable: flickable
    readonly property alias useKitHeader: kitHeaderLoader.used

    default property list<QtObject> contentParts
    readonly property var contentItems: root.contentParts.filter(part => part instanceof Item)
    readonly property Item contentChild: root.contentItems[0] ?? null

    readonly property Reads readers: Reads {
        of: root.reads
    }

    // What the keyboard is at comes into sight
    Window.onActiveFocusItemChanged: {
        const item = Window.activeFocusItem;
        let up = item;
        while (up && up !== root.contentChild)
            up = up.parent;
        if (!up || !item.activeFocusOnTab)
            return;
        const room = Tokens.padding.extraLarge * 2;
        const y = item.mapToItem(flickable.contentItem, 0, 0).y;
        const lowest = Math.max(-flickable.topMargin, flickable.contentHeight + flickable.bottomMargin - flickable.height);
        if (y - room < flickable.contentY)
            flickable.contentY = Math.max(-flickable.topMargin, y - room);
        else if (y + item.height + room > flickable.contentY + flickable.height)
            flickable.contentY = Math.min(lowest, y + item.height + room - flickable.height);
    }

    spacing: SettingsKit.active ? SettingsKit.numberValue("sectionSpacing", Tokens.spacing.extraLargeIncreased) : Tokens.spacing.extraLargeIncreased

    MouseArea { // Prevent clicks from reaching flickable
        z: 1
        Layout.fillWidth: true
        Layout.maximumWidth: root.useKitHeader ? root.maxContentW : -1
        implicitWidth: root.useKitHeader ? kitHeaderLoader.implicitWidth : header.implicitWidth
        implicitHeight: (root.useKitHeader ? kitHeaderLoader.implicitHeight : header.implicitHeight) - Layout.bottomMargin
        Layout.bottomMargin: -flickable.topMargin // Extra height to block clicks on flickable top margin
        onClicked: focus = true

        KitPart {
            id: kitHeaderLoader

            name: "PageBase"
            given: ({ control: root })
            anchors.left: parent.left
            anchors.right: parent.right
        }

        RowLayout {
            id: header

            visible: !root.useKitHeader
            spacing: Tokens.spacing.largeIncreased

            Loader {
                visible: active
                active: root.isSubPage
                asynchronous: true
                sourceComponent: IconButton {
                    icon: "arrow_back"
                    font: Tokens.font.icon.medium
                    type: IconButton.Tonal
                    isRound: true
                    inactiveColour: Colours.tPalette.surfaceContainerHigh
                    inactiveOnColour: Colours.palette.onSurfaceVariant
                    onClicked: root.nState.closeSubPage()
                }
            }

            StyledText {
                Layout.fillWidth: true
                text: root.title
                font: Tokens.font.title.large
                elide: Text.ElideRight
            }
        }
    }

    VerticalFadeFlickable {
        id: flickable

        Layout.fillWidth: true
        Layout.maximumWidth: root.useKitHeader ? root.maxContentW : -1
        Layout.fillHeight: true

        Layout.topMargin: -topMargin
        topMargin: root.useKitHeader ? 0 : Tokens.padding.large
        bottomMargin: Tokens.padding.extraLarge

        // A kit's header is see-through: cut the page below it, without a fade
        layer.enabled: !root.useKitHeader && !(atYBeginning && atYEnd)

        contentHeight: root.contentChild?.implicitHeight ?? 0
        contentItem.children: root.contentItems

        TapHandler {
            onTapped: flickable.focus = true
        }
    }
}
