import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.drawers
import qs.modules.nexus
import qs.modules.nexus.common

ConnectedRect {
    id: root

    property alias icon: icon.text
    property alias label: label.text
    property alias status: status.text
    property bool keepPopupAsChild
    property string kitName
    readonly property bool useKit: kitLoader.used
    readonly property alias popup: popup
    default required property Item content

    useKitChrome: SettingsKit.active
    Layout.fillWidth: true
    implicitHeight: root.useKit ? kitLoader.implicitHeight : navLayout.implicitHeight + navLayout.anchors.margins * 2
    z: kitLoader.item?.expanded ? 10 : 0

    KitLoader {
        id: kitLoader

        row: root
        name: root.kitName
    }

    StateLayer {
        id: stateLayer

        visible: !root.useKit
        manualHoverOverride: popup.hovered && !popup.open
        onClicked: popup.open = true
    }

    RowLayout {
        id: navLayout

        visible: !root.useKit
        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        spacing: Tokens.spacing.medium

        MaterialIcon {
            id: icon

            color: root.kitStyled ? SettingsKit.colorValue("fg", Colours.palette.onSurfaceVariant) : Colours.palette.onSurfaceVariant
            fontStyle: Tokens.font.icon.medium
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                id: label

                Layout.fillWidth: true
                color: root.kitStyled ? SettingsKit.colorValue("fg", Colours.palette.onSurface) : Colours.palette.onSurface
                font: Tokens.font.body.small
                elide: Text.ElideRight
            }

            StyledText {
                id: status

                Layout.fillWidth: true
                visible: text
                color: root.kitStyled ? SettingsKit.colorValue("subfg", Colours.palette.onSurfaceVariant) : Colours.palette.onSurfaceVariant
                font: Tokens.font.label.small
                elide: Text.ElideRight
                animate: true
            }
        }

        Item {
            id: triggerArea

            implicitWidth: popup.implicitWidth
            implicitHeight: popup.implicitHeight

            TransformWatcher {
                id: tWatcher

                a: area.parent
                b: triggerArea
            }

            MouseArea {
                id: area

                parent: {
                    if (root.keepPopupAsChild || root.useKit || !QsWindow.window)
                        return triggerArea;

                    const win = QsWindow.window;
                    const contentWin = win as ContentWindow; // If inside the drawer content window, put it inside the interaction wrapper so hover works
                    return contentWin ? contentWin.interactionWrapper : (win as QsWindow).contentItem;
                }
                anchors.fill: parent
                visible: root.visible
                enabled: popup.open
                hoverEnabled: popup.open
                cursorShape: popup.open ? Qt.ArrowCursor : undefined
                z: popup.animDriver > 0 ? 1 : 0

                onClicked: popup.open = false

                Keys.onEscapePressed: popup.open = false

                // Opened with the keyboard: it goes in, and back to the row at the end
                property bool byKeys

                Connections {
                    target: popup

                    function onOpenChanged(): void {
                        if (popup.open) {
                            area.byKeys = stateLayer.activeFocus;
                            Qt.callLater(() => {
                                if (!area.activeFocus && popup.open)
                                    (area.byKeys ? area.nextItemInFocusChain(true) ?? area : area).forceActiveFocus();
                            });
                        } else if (area.byKeys) {
                            stateLayer.forceActiveFocus();
                        }
                    }
                }

                BlobPopup {
                    id: popup

                    x: {
                        CUtils.dependency(tWatcher.transform);
                        return triggerArea.mapToItem(area.parent, 0, 0).x;
                    }
                    y: {
                        CUtils.dependency(tWatcher.transform);
                        return triggerArea.mapToItem(area.parent, 0, 0).y;
                    }
                    padding: Tokens.padding.small
                    content: root.content
                    pressOverride: stateLayer.pressed
                    hoverOverride: stateLayer.containsMouse
                    color: root.kitStyled
                        ? (open || hovered || stateLayer.containsMouse
                            ? SettingsKit.colorValue("cardHover", Colours.palette.secondaryContainer)
                            : SettingsKit.colorValue("inputBg", Colours.palette.surfaceContainerHighest))
                        : (open || hovered || stateLayer.containsMouse ? Colours.palette.secondaryContainer : Colours.palette.surfaceContainerHighest)
                }
            }
        }
    }
}
