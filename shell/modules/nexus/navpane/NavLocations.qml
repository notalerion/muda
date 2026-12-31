pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.containers
import qs.modules.nexus

VerticalFadeFlickable {
    id: root

    required property NexusState nState
    // Kinds together, in this order; a search keeps the pages that have every word
    readonly property var found: {
        const kinds = ["appearance", "connectivity", "system", "shell", "about"];
        const words = root.nState.searchText.toLowerCase().split(/\s+/).filter(Boolean);
        return PageRegistry.pages.map((page, at) => ({ page, at })).filter(p => {
            if (p.page.underConstruction)
                return false;
            const text = `${p.page.label} ${p.page.description} ${p.page.words ?? ""}`.toLowerCase();
            return words.every(w => text.includes(w));
        }).sort((a, b) => kinds.indexOf(a.page.category) - kinds.indexOf(b.page.category) || a.at - b.at);
    }

    function openFirst(): void {
        if (root.nState.searchText && root.found.length > 0)
            root.nState.currentPageIdx = root.found[0].at;
    }

    // The chosen page is in sight, away from the faded edges
    function reveal(row = list.itemAt(root.found.findIndex(p => p.at === root.nState.currentPageIdx))): void {
        if (!row)
            return;
        const room = Tokens.padding.extraLarge * 4;
        const lowest = Math.max(-root.topMargin, root.contentHeight + root.bottomMargin - root.height);
        if (row.y - room < root.contentY)
            root.contentY = Math.max(-root.topMargin, row.y - room);
        else if (row.y + row.height + room > root.contentY + root.height)
            root.contentY = Math.min(lowest, row.y + row.height + room - root.height);
    }

    onFoundChanged: root.contentY = -root.topMargin
    onHeightChanged: root.reveal()
    onContentHeightChanged: root.reveal()

    Connections {
        function onCurrentPageIdxChanged(): void {
            root.reveal();
        }

        target: root.nState
    }

    topMargin: Tokens.padding.large
    bottomMargin: Tokens.padding.large
    contentHeight: content.implicitHeight

    TapHandler {
        onTapped: root.focus = true
    }

    StyledText {
        visible: root.found.length === 0
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: Tr.tr("Nothing found")
        color: Colours.palette.onSurfaceVariant
    }

    ColumnLayout {
        id: content

        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Tokens.spacing.extraSmall

        Repeater {
            id: list

            model: root.found

            StyledRect {
                id: item

                required property var modelData
                required property int index
                readonly property var page: item.modelData.page
                readonly property alias surface: stateLayer

                readonly property bool isCurrentPage: item.modelData.at === root.nState.currentPageIdx
                readonly property bool isCategoryStart: index === 0 || root.found[index - 1]?.page.category !== page.category
                readonly property bool isCategoryEnd: index === list.model.length - 1 || root.found[index + 1]?.page.category !== page.category

                Layout.fillWidth: true
                Layout.topMargin: index !== 0 && isCategoryStart ? Tokens.spacing.medium : 0
                implicitHeight: {
                    const h = layout.implicitHeight + layout.anchors.margins * 2;
                    return h % 2 === 0 ? h : h + 1;
                }

                color: isCurrentPage ? Colours.palette.secondaryContainer : Colours.layer(Colours.palette.surfaceContainerHigh, 2)

                topLeftRadius: stateLayer.pressed ? Tokens.rounding.medium : isCurrentPage ? Tokens.rounding.extraLargeIncreased : isCategoryStart ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
                topRightRadius: stateLayer.pressed ? Tokens.rounding.medium : isCurrentPage ? Tokens.rounding.extraLargeIncreased : isCategoryStart ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
                bottomLeftRadius: stateLayer.pressed ? Tokens.rounding.medium : isCurrentPage ? Tokens.rounding.extraLargeIncreased : isCategoryEnd ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
                bottomRightRadius: stateLayer.pressed ? Tokens.rounding.medium : isCurrentPage ? Tokens.rounding.extraLargeIncreased : isCategoryEnd ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall

                RadiusBehavior on topLeftRadius {}
                RadiusBehavior on topRightRadius {}
                RadiusBehavior on bottomLeftRadius {}
                RadiusBehavior on bottomRightRadius {}

                StateLayer {
                    id: stateLayer

                    anchors.fill: parent
                    topLeftRadius: parent.topLeftRadius
                    topRightRadius: parent.topRightRadius
                    bottomLeftRadius: parent.bottomLeftRadius
                    bottomRightRadius: parent.bottomRightRadius

                    onClicked: root.nState.currentPageIdx = item.modelData.at

                    // One stop for Tab, the arrows go through the list
                    activeFocusOnTab: tab && (activeFocus || item.isCurrentPage || item.index === 0 && !root.found.some(p => p.at === root.nState.currentPageIdx))
                    onActiveFocusChanged: {
                        if (activeFocus)
                            root.reveal(item);
                    }
                    Keys.onUpPressed: list.itemAt(item.index - 1)?.surface.forceActiveFocus()
                    Keys.onDownPressed: list.itemAt(item.index + 1)?.surface.forceActiveFocus()
                }

                RowLayout {
                    id: layout

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.large
                    spacing: Tokens.spacing.medium

                    StyledRect {
                        Layout.fillHeight: true
                        Layout.topMargin: -1
                        Layout.bottomMargin: -1
                        implicitWidth: height

                        radius: Tokens.rounding.full
                        color: item.isCurrentPage ? Colours.palette.primary : Colours.palette.secondaryContainer

                        MaterialIcon {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: 1

                            text: item.page.icon
                            color: item.isCurrentPage ? Colours.palette.onPrimary : Colours.palette.onSecondaryContainer
                            fontStyle: Tokens.font.icon.builders.medium.weight(Font.Medium).build()
                            grade: 25
                            fill: item.page.noFill ? 0 : 1
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: item.page.label
                            font: Tokens.font.body.medium
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: item.page.description
                            color: Colours.palette.onSurfaceVariant
                            font: Tokens.font.label.small
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }

    component RadiusBehavior: Behavior {
        Anim {
            type: Anim.DefaultEffects
        }
    }
}
