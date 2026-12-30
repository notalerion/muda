// SPDX-License-Identifier: GPL-3.0-or-later
// What was searched, or one whole row of home. Draws only the cards that are seen
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "kit" as Kit
import "parts" as Parts

GridView {
    id: root

    property var ui: null
    readonly property var model_: ui.model
    readonly property bool searches: model_.page === "search"
    readonly property int side: width >= 700 ? 28 : 16
    readonly property int columns: Math.max(1, Math.floor((width - 2 * side + 12) / 282))

    leftMargin: side
    rightMargin: side - 12
    cellWidth: Math.floor((width - 2 * side + 12) / columns)
    cellHeight: 104
    boundsBehavior: Flickable.StopAtBounds
    keyNavigationEnabled: true
    model: ScriptModel {
        values: root.model_.shown
    }
    ScrollBar.vertical: Kit.Bar {
        ui: root.ui
    }
    onAtYEndChanged: if (atYEnd && count) model_.more()

    header: Item {
        width: root.width - 2 * root.side
        height: 68

        Kit.Words {
            y: 18
            width: parent.width
            ui: root.ui
            size: 24
            strong: true
            text: root.searches ? root.model_.tr("Results for \"%1\"").arg(root.model_.query.trim()) : root.model_.kindName(root.model_.kind)
        }
    }

    // Arrows go from card to card
    delegate: FocusScope {
        id: place

        required property string modelData
        required property int index

        width: root.cellWidth
        height: root.cellHeight

        Card {
            width: parent.width - 12
            focus: true
            ui: root.ui
            app: place.modelData
            onActiveFocusChanged: if (activeFocus) root.currentIndex = place.index
        }
    }

    // Programs made by other users: only when asked, because the words go to their server
    footer: Item {
        readonly property bool offers: root.searches && !root.model_.reading && root.model_.sources.aur === true && !root.model_.askedAur && root.model_.query.trim().length > 1

        width: root.width - 2 * root.side
        height: offers ? offer.height + 48 : 32

        Rectangle {
            id: offer

            visible: parent.offers
            y: root.count ? 12 : 220
            width: parent.width - 0
            height: 72
            radius: 8
            color: root.ui.card
            border.color: root.ui.cardStroke

            Kit.Words {
                x: 16
                y: 15
                width: button.x - 32
                ui: root.ui
                size: 14
                text: root.model_.tr("Not what you are looking for?")
            }

            Kit.Words {
                x: 16
                y: 38
                width: button.x - 32
                ui: root.ui
                color: root.ui.dim
                text: root.model_.tr("There are more programs made by other users. Your words are sent to aur.archlinux.org.")
            }

            Parts.PushButton {
                id: button

                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                text: root.model_.tr("Look there")
                onClicked: root.model_.searchAur()
            }
        }
    }

    Nothing {
        readonly property bool there: root.searches && root.model_.searching && root.model_.askedAur

        visible: root.count === 0 && (root.model_.reading || there)
        parent: root
        anchors.horizontalCenter: parent.horizontalCenter
        y: 110
        ui: root.ui
        glyph: "search"
        text: there ? root.model_.tr("Searching") : root.model_.tr("Reading the lists of programs")
        more: there ? "" : root.model_.tr("This takes a moment the first time.")
    }

    Nothing {
        visible: root.count === 0 && root.searches && !root.model_.searching && root.model_.ready && !root.model_.reading
        parent: root
        anchors.horizontalCenter: parent.horizontalCenter
        y: 110
        ui: root.ui
        glyph: "search"
        text: root.model_.tr("Nothing found")
        more: root.model_.tr("Try another word, or what you want to do with it.")
    }
}
