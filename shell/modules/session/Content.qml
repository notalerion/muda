pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.services
import qs.utils

Column {
    id: root

    required property ScreenState screenState

    padding: Tokens.padding.large
    rightPadding: CUtils.clamp(padding - Config.border.thickness, 0, padding)
    bottomPadding: padding + labelSpace
    spacing: Tokens.spacing.large + labelSpace

    readonly property real labelSpace: labelMetrics.height

    TextMetrics {
        id: labelMetrics

        font: Tokens.font.body.small
        text: "Ag"
    }

    SessionButton {
        id: logout

        icon: Config.session.icons.logout
        command: Config.session.commands.logout
        name: Tr.tr("Sign out")
        asks: true

        KeyNavigation.down: shutdown

        Component.onCompleted: forceActiveFocus()

        Connections {
            function onLauncherChanged(): void {
                if (!root.screenState.launcher)
                    logout.forceActiveFocus();
            }

            target: root.screenState
        }
    }

    SessionButton {
        id: shutdown

        icon: Config.session.icons.shutdown
        command: Config.session.commands.shutdown
        name: Tr.tr("Shut down")
        asks: true

        KeyNavigation.up: logout
        KeyNavigation.down: hibernate.visible ? hibernate : screenOff
    }

    Loader {
        active: Config.paths.sessionGif.trim() !== "" && others.count === 0

        sourceComponent: AnimatedImage {
            width: Tokens.sizes.session.button
            height: Tokens.sizes.session.button
            sourceSize.width: width * ((QsWindow.window as QsWindow)?.devicePixelRatio ?? 1)

            playing: visible
            asynchronous: true
            speed: Config.general.sessionGifSpeed
            source: Paths.absolutePath(Config.paths.sessionGif)
            fillMode: AnimatedImage.PreserveAspectFit
        }
    }

    SessionButton {
        id: hibernate

        visible: Power.canHibernate
        icon: Config.session.icons.hibernate
        command: Config.session.commands.hibernate
        name: Tr.tr("Hibernate")

        KeyNavigation.up: shutdown
        KeyNavigation.down: screenOff
    }

    SessionButton {
        id: screenOff

        icon: "desktop_access_disabled"
        command: ["screen-off"]
        name: Tr.tr("Screen off")
        closes: true

        KeyNavigation.up: hibernate.visible ? hibernate : shutdown
        KeyNavigation.down: reboot
    }

    SessionButton {
        id: reboot

        icon: Config.session.icons.reboot
        command: Config.session.commands.reboot
        name: Tr.tr("Restart")
        asks: true

        KeyNavigation.up: screenOff
        KeyNavigation.down: others.count > 0 ? others.itemAt(0) : null
    }

    Repeater {
        id: others

        model: SettingsKit.services?.session?.otherSystems ?? []

        SessionButton {
            required property var modelData
            required property int index

            icon: "swap_horiz"
            command: []
            name: modelData.text
            label: modelData.name
            asks: true
            run: modelData.run

            KeyNavigation.up: index > 0 ? others.itemAt(index - 1) : reboot
            KeyNavigation.down: index + 1 < others.count ? others.itemAt(index + 1) : null
        }
    }

    component SessionButton: IconButton {
        id: button

        required property list<string> command
        required property string name
        property string label: name
        property var run: null
        property bool asks: false // ends work: a second press does it
        property bool closes: false
        property bool armed: false

        function exec(): void {
            if (asks && !armed) {
                forceActiveFocus();
                armed = true;
                return;
            }
            armed = false;
            if (closes)
                root.screenState.session = false;
            if (run)
                run();
            else if (!Power.exec(command))
                Quickshell.execDetached(command);
        }

        implicitWidth: Tokens.sizes.session.button
        implicitHeight: Tokens.sizes.session.button

        onActiveFocusChanged: if (!activeFocus)
            armed = false

        Timer {
            running: button.armed
            interval: 4000
            onTriggered: button.armed = false
        }

        StyledText {
            anchors.top: parent.bottom
            anchors.topMargin: Tokens.spacing.extraSmall
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, button.width + root.leftPadding + root.rightPadding)
            text: button.armed ? Tr.tr("Press again") : button.label
            color: button.armed ? Colours.palette.error : Colours.palette.onSurfaceVariant
            font: Tokens.font.body.small
            elide: Text.ElideRight
        }

        inactiveColour: armed ? Colours.palette.errorContainer : activeFocus ? Colours.palette.secondaryContainer : Colours.tPalette.surfaceContainer
        inactiveOnColour: armed ? Colours.palette.onErrorContainer : activeFocus ? Colours.palette.onSecondaryContainer : Colours.palette.onSurface
        radius: pressed ? Tokens.rounding.medium : activeFocus ? Tokens.rounding.extraLarge : Tokens.rounding.largeIncreased
        font: Tokens.font.icon.builders.large.scale(1.3).build()
        onClicked: exec()

        Keys.onEnterPressed: exec()
        Keys.onReturnPressed: exec()
        Keys.onEscapePressed: root.screenState.session = false
        Keys.onPressed: event => {
            if (!Config.session.vimKeybinds)
                return;

            if (event.modifiers & Qt.ControlModifier) {
                if ((event.key === Qt.Key_J || event.key === Qt.Key_N) && KeyNavigation.down) {
                    KeyNavigation.down.focus = true;
                    event.accepted = true;
                } else if ((event.key === Qt.Key_K || event.key === Qt.Key_P) && KeyNavigation.up) {
                    KeyNavigation.up.focus = true;
                    event.accepted = true;
                }
            } else if (event.key === Qt.Key_Tab && KeyNavigation.down) {
                KeyNavigation.down.focus = true;
                event.accepted = true;
            } else if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                if (KeyNavigation.up) {
                    KeyNavigation.up.focus = true;
                    event.accepted = true;
                }
            }
        }
    }
}
