pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Components
import Caelestia.Config
import Caelestia.Scheme
import qs.services

OverlayLoader {
    id: root

    property bool annotate
    property rect region
    property bool canReadText
    property var secondsToWait: []
    property var stills: []

    signal saved(path: string)
    signal copied(path: string)
    signal failed
    signal unsupported
    signal textWanted(path: string)
    signal waitAsked(seconds: int)
    signal chosen(region: rect, readText: bool)
    signal longAsked(region: rect)

    onTextWanted: open = false
    onSaved: open = false
    onCopied: open = false
    onFailed: open = false
    onUnsupported: open = false
    onWaitAsked: open = false
    onChosen: open = false
    onLongAsked: open = false

    Scope {
        id: scope

        readonly property CaptureState cState: CaptureState {
            annotate: root.annotate
            annotating: root.region.width > 0 && root.region.height > 0
            selection.empty: !(root.region.width > 0 && root.region.height > 0)
            selection.start: Qt.point(root.region.x, root.region.y)
            selection.end: Qt.point(root.region.x + root.region.width, root.region.y + root.region.height)
            Component.onCompleted: open = Qt.binding(() => root.open)

            selection.canReadText: root.canReadText
            selection.canScroll: !root.annotate
            selection.secondsToWait: root.secondsToWait
            selection.onWaitAsked: seconds => root.waitAsked(seconds)
            onCancelled: root.cancelled()
        }

        CaptureSession {
            id: captureSession

            document.font: Tokens.font.body.medium
            document.color: Colours.palette.error
            document.backgroundColor: Colours.palette.surface
            document.textPadding: TokenConfig.appearance.padding.small
            document.radius: TokenConfig.appearance.rounding.small

            onSaved: path => scope.cState.selection.readText ? root.textWanted(path) : root.saved(path)
            onCopied: path => root.copied(path)
            onSaveFailed: root.failed()
            onCopyFailed: root.failed()
            onUnsupported: root.unsupported()
        }

        Variants {
            model: Screens.screens

            OverlayWindow {
                id: win

                name: "capture-overlay"
                open: root.open

                CaptureSurface {
                    anchors.fill: parent
                    cState: scope.cState
                    screen: win.modelData
                    session: captureSession
                    stills: root.stills
                    onChosen: region => scope.cState.selection.scrolls ? root.longAsked(region) : root.chosen(region, scope.cState.selection.readText)
                    contentOpacity: root.contentOpacity
                }
            }
        }
    }
}
