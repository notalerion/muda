// From: CaptureOverlay.qml, its windows
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Components
import Caelestia.Config
import Caelestia.Scheme
import qs.services

Scope {
    id: scope

    required property var overlay

    readonly property CaptureState cState: CaptureState {
        annotate: scope.overlay.annotate
        annotating: scope.overlay.region.width > 0 && scope.overlay.region.height > 0
        selection.empty: !(scope.overlay.region.width > 0 && scope.overlay.region.height > 0)
        selection.start: Qt.point(scope.overlay.region.x, scope.overlay.region.y)
        selection.end: Qt.point(scope.overlay.region.x + scope.overlay.region.width, scope.overlay.region.y + scope.overlay.region.height)
        Component.onCompleted: open = Qt.binding(() => scope.overlay.open)

        selection.canReadText: scope.overlay.canReadText
        selection.canScroll: !scope.overlay.annotate
        selection.secondsToWait: scope.overlay.secondsToWait
        selection.onWaitAsked: seconds => scope.overlay.waitAsked(seconds)
        onCancelled: scope.overlay.cancelled()
    }

    CaptureSession {
        id: captureSession

        document.font: Tokens.font.body.medium
        document.color: Colours.palette.error
        document.backgroundColor: Colours.palette.surface
        document.textPadding: TokenConfig.appearance.padding.small
        document.radius: TokenConfig.appearance.rounding.small

        onSaved: path => scope.cState.selection.readText ? scope.overlay.textWanted(path) : scope.overlay.saved(path)
        onCopied: path => scope.overlay.copied(path)
        onSaveFailed: scope.overlay.failed()
        onCopyFailed: scope.overlay.failed()
        onUnsupported: scope.overlay.unsupported()
    }

    Variants {
        model: Screens.screens

        OverlayWindow {
            id: win

            name: "capture-overlay"
            open: scope.overlay.open

            CaptureSurface {
                anchors.fill: parent
                cState: scope.cState
                screen: win.modelData
                session: captureSession
                stills: scope.overlay.stills
                onChosen: region => scope.cState.selection.scrolls ? scope.overlay.longAsked(region) : scope.overlay.chosen(region, scope.cState.selection.readText)
                contentOpacity: scope.overlay.contentOpacity
            }
        }
    }
}
