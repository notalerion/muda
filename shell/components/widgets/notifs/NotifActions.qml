pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Models
import Caelestia.Scheme
import qs.components.controls
import qs.services
import qs.utils

ButtonRow {
    id: root

    required property NotifData notif
    required property color buttonColour

    property bool choosable: false
    property bool choosing: false

    readonly property var copies: NoticeCopy.offer(root.notif)
    readonly property var buttons: [...root.notif.actions].filter(a => a.identifier !== "default" && (root.notif.hasActionIcons || String(a.text ?? "").trim() !== ""))

    readonly property color fillColour: notif.urgency === NotifData.Critical ? Colours.palette.secondary : buttonColour
    readonly property color buttonTextColour: notif.urgency === NotifData.Critical ? Colours.palette.onSecondary : Colours.palette.onSurfaceVariant

    function invoke(action: var): void {
        action.invoke();
        if (!notif.resident)
            notif.dismiss();
    }

    spacing: Tokens.spacing.extraSmall

    IconButton {
        isRound: true
        shapeMorph: true
        fillWidth: root.buttons.length === 0
        inactiveColour: root.fillColour
        inactiveOnColour: root.buttonTextColour
        icon: "close"
        padding: Tokens.padding.extraSmall
        onClicked: root.notif.dismiss()
    }

    Repeater {
        model: root.buttons

        delegate: root.notif.hasActionIcons ? iconAction : textAction
    }

    CopyButton {
        what: "text"
        sign: "content_copy"
    }

    CopyButton {
        what: "link"
        sign: "link"
    }

    IconButton {
        visible: root.choosable
        isRound: true
        shapeMorph: true
        fillWidth: root.buttons.length === 0
        inactiveColour: root.fillColour
        inactiveOnColour: root.buttonTextColour
        icon: "more_horiz"
        padding: Tokens.padding.extraSmall
        Accessible.name: Tr.tr("Choices for this program")
        onClicked: root.choosing = !root.choosing
    }

    component CopyButton: IconButton {
        id: copier

        required property string what
        required property string sign
        readonly property var copy: root.copies.find(c => c.what === copier.what) ?? null

        visible: copier.copy !== null
        isRound: true
        shapeMorph: true
        fillWidth: root.buttons.length === 0
        inactiveColour: root.fillColour
        inactiveOnColour: root.buttonTextColour
        icon: NoticeCopy.done === NoticeCopy.keyOf(root.notif, copier.what) ? "inventory" : copier.sign
        padding: Tokens.padding.extraSmall
        Accessible.name: copier.copy?.text ?? ""
        onClicked: NoticeCopy.take(root.notif, copier.what)
        label.animate: true
    }

    Component {
        id: textAction

        TextButton {
            required property var modelData

            isRound: true
            shapeMorph: true
            fillWidth: true
            inactiveColour: root.fillColour
            inactiveOnColour: root.buttonTextColour
            text: modelData.text
            onClicked: root.invoke(modelData)

            label.horizontalAlignment: Text.AlignHCenter
            label.anchors.left: left
            label.anchors.right: right
            label.anchors.verticalCenter: verticalCenter
            label.anchors.centerIn: undefined
            label.anchors.margins: Tokens.padding.medium
            label.elide: Text.ElideRight
        }
    }

    Component {
        id: iconAction

        ButtonBase {
            id: button

            required property var modelData

            isRound: true
            shapeMorph: true
            fillWidth: true
            padding: Tokens.padding.extraSmall
            inactiveColour: root.fillColour
            inactiveOnColour: root.buttonTextColour
            implicitWidth: implicitHeight
            implicitHeight: icon.implicitHeight + padding * 2
            onClicked: root.invoke(modelData)

            IconImage {
                id: icon

                anchors.centerIn: parent
                implicitSize: Math.round(Tokens.font.icon.medium.pointSize * 1.3)
                asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                source: Icons.apps.icon(button.modelData.identifier)
            }
        }
    }
}
