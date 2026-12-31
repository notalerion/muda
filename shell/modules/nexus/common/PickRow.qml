// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.containers
import qs.components.controls
import qs.modules.nexus

// A row with a long list to search in, opened like the one of the default apps. choices: [{ text, value }]
PopupRow {
    id: root

    required property PageBase page
    property var choices: []
    property var value: null
    property string fallbackText
    readonly property int room: {
        CUtils.dependency(root.popup.open);
        CUtils.dependency(root.page.flickable.contentY);
        return root.page.flickable.height - root.mapToItem(root.page.flickable, 0, 0).y - Tokens.padding.large - Tokens.padding.extraExtraLarge;
    }

    property string subtext
    readonly property var menuItems: root.choices
    readonly property var active: root.choices.find(c => c.value === root.value) ?? null

    signal picked(value: var)
    signal selected(item: var)

    kitName: "SelectRow"
    onSelected: item => root.picked(item.value)

    icon: "list"
    popup.icon: "unfold_more"
    status: [root.active?.text ?? root.fallbackText, root.subtext].filter(Boolean).join("  ·  ")
    opacity: root.enabled || root.useKit ? 1 : 0.5
    keepPopupAsChild: {
        if (root.page.nState.animatingContainer || root.page.opacity < 1)
            return true;

        let p = root.page.parent;
        while (p && p.objectName !== "PageContainer")
            p = p.parent;
        return p?.opacity < 1;
    }
    popup.topMovement: Math.max(Tokens.sizes.nexus.minPopupHeight - root.room, Tokens.padding.large)

    Loader {
        anchors.centerIn: parent
        active: root.popup.animDriver > 0

        sourceComponent: ColumnLayout {
            spacing: Tokens.spacing.small

            SearchBar {
                id: search

                Layout.fillWidth: true
                visible: root.choices.length > 8
                topPadding: Tokens.padding.medium
                bottomPadding: Tokens.padding.medium
                bg.color: Colours.layer(Colours.palette.surfaceContainer, 2)
                placeholderText: Tr.tr("Search")
                Component.onCompleted: {
                    if (visible)
                        forceActiveFocus();
                }
            }

            VerticalFadeListView {
                id: list

                readonly property string wanted: search.text.trim().toLowerCase()

                implicitWidth: Tokens.sizes.nexus.popupWidth
                implicitHeight: root.choices.length > 8 ? CUtils.clamp(root.room, Tokens.sizes.nexus.minPopupHeight, Tokens.sizes.nexus.maxPopupHeight) - search.implicitHeight - parent.spacing : contentHeight
                model: root.choices.filter(c => c.text.toLowerCase().includes(list.wanted))
                Component.onCompleted: positionViewAtIndex(Math.max(0, root.choices.findIndex(c => c.value === root.value)), ListView.Center)

                delegate: StateLayer {
                    id: choice

                    required property var modelData
                    readonly property bool chosen: choice.modelData.value === root.value

                    anchors.fill: undefined
                    anchors.left: list.contentItem.left
                    anchors.right: list.contentItem.right
                    implicitHeight: words.implicitHeight + Tokens.padding.medium * 2
                    radius: Tokens.rounding.small
                    onClicked: {
                        root.popup.open = false;
                        root.picked(choice.modelData.value);
                    }

                    StyledText {
                        id: words

                        anchors.left: parent.left
                        anchors.right: mark.left
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: Tokens.padding.medium
                        text: choice.modelData.text
                        color: choice.chosen ? Colours.palette.primary : Colours.palette.onSurface
                        elide: Text.ElideRight
                    }

                    MaterialIcon {
                        id: mark

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.rightMargin: Tokens.padding.medium
                        text: "check"
                        color: Colours.palette.primary
                        fontStyle: Tokens.font.icon.small
                        opacity: choice.chosen ? 1 : 0
                    }
                }
            }
        }
    }
}
