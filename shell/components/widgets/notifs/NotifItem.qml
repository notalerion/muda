pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Models
import Caelestia.Scheme
import qs.components
import qs.services

StyledRect {
    id: root

    required property NotifData modelData
    required property bool expanded
    required property color expandedColour
    required property color avatarColour
    required property color buttonColour
    property bool showAvatar: true
    property bool single: false
    property bool ready: true
    property bool locked: false
    readonly property var sender: NoticeSenders.ofNotice(root.modelData.id)
    readonly property bool wordless: root.locked && root.sender?.lock === false
    readonly property string title: root.wordless ? Tr.tr("New notification") : root.modelData.summary
    property real headerHeight
    property real headerTitleWidth

    readonly property bool critical: modelData.urgency === NotifData.Critical
    readonly property bool low: modelData.urgency === NotifData.Low
    // Text fetches the pictures that Markdown and HTML name: https://doc.qt.io/qt-6/qml-qtquick-text.html#textFormat-prop
    readonly property string bodyWithoutPictures: root.wordless ? "" : root.modelData.body.replace(/!\[/g, "!\\[").replace(/<(?!\/?(?:b|i|u|a|br\s*\/?)>|a\s+href=(["'])(?:https?|mailto):[^"'\s<>]*\1\s*>)/gi, "&lt;")
    readonly property StyledText body: (expandedContent.item as ExpandedBody)?.body ?? null
    readonly property real padding: single ? 0 : Tokens.padding.medium
    readonly property real headerSummaryOffset: -(headerHeight + summaryHeightMetrics.height) / 2
    readonly property real inset: expanded ? padding : 0
    readonly property real summaryOffset: single && !expanded ? headerSummaryOffset : inset
    readonly property real compactBodyOffset: single ? 0 : dummySummary.width + Tokens.spacing.small
    readonly property real nonAnimHeight: {
        if (!expanded)
            return summaryHeightMetrics.height;
        const contentHeight = summary.implicitHeight + expandedContent.implicitHeight + expandedContent.anchors.topMargin + padding * 2;
        return single ? contentHeight : Math.max(contentHeight, TokenConfig.sizes.notifs.image + Tokens.padding.extraSmall * 2);
    }

    signal linkActivated

    implicitHeight: nonAnimHeight

    radius: Tokens.rounding.medium
    color: {
        const c = root.critical ? Colours.palette.secondaryContainer : root.expandedColour;
        return expanded && !single ? c : Qt.alpha(c, 0);
    }

    TextMetrics {
        id: summaryHeightMetrics

        font: dummySummary.font
        text: " " // Use this height to prevent weird characters from changing the line height
    }

    TextMetrics {
        id: summaryMetrics

        font: dummySummary.font
        text: root.title
        elide: Text.ElideRight
        elideWidth: root.single ? root.headerTitleWidth : root.width
    }

    ShownLoader {
        id: avatar

        shouldBeActive: root.expanded && root.showAvatar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.topMargin: Tokens.padding.extraSmall
        anchors.leftMargin: -(TokenConfig.sizes.notifs.image + Tokens.spacing.medium)

        sourceComponent: NotifAvatar {
            owner: root.modelData
            image: root.wordless ? "" : root.modelData.image
            icon: root.modelData.appIcon
            urgency: root.modelData.urgency
            lowFillColour: root.avatarColour
            summary: root.title
            progress: root.modelData.progress / 100
        }
    }

    ShownLoader {
        id: compactSummary

        shouldBeActive: !root.expanded
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.leftMargin: root.inset
        anchors.topMargin: root.summaryOffset

        sourceComponent: StyledText {
            animate: root.ready
            text: summaryMetrics.elidedText
            color: root.critical ? Colours.palette.onSecondaryContainer : root.low ? Colours.palette.onSurfaceVariant : Colours.palette.onSurface
        }

        Behavior on anchors.leftMargin {
            Anim {}
        }

        Behavior on anchors.topMargin {
            Anim {}
        }
    }

    StyledText {
        id: dummySummary

        anchors.top: parent.top
        anchors.left: parent.left

        visible: false
        text: root.title
    }

    ShownLoader {
        id: compactBody

        shouldBeActive: !root.expanded
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.inset + root.compactBodyOffset
        anchors.topMargin: root.single && root.expanded ? summary.implicitHeight + expandedContent.anchors.topMargin : root.inset

        sourceComponent: StyledText {
            animate: root.ready
            textFormat: Text.RichText
            text: CUtils.elideMarkdown(root.bodyWithoutPictures, font, root.width - root.compactBodyOffset)
            color: root.critical ? Colours.palette.secondary : root.low ? Colours.palette.onSurfaceVariant : Colours.palette.onSurfaceVariant
        }

        Behavior on anchors.leftMargin {
            Anim {}
        }

        Behavior on anchors.topMargin {
            Anim {}
        }
    }

    ShownLoader {
        id: summary

        shouldBeActive: root.expanded
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.leftMargin: root.inset
        anchors.topMargin: root.summaryOffset
        width: root.width - root.padding * 2 - timeStr.implicitWidth - Tokens.spacing.small

        sourceComponent: StyledText {
            animate: root.ready
            text: root.title
            color: root.critical ? Colours.palette.onSecondaryContainer : root.low ? Colours.palette.onSurfaceVariant : Colours.palette.onSurface
            wrapMode: Text.WordWrap
        }

        Behavior on anchors.leftMargin {
            Anim {}
        }

        Behavior on anchors.topMargin {
            Anim {}
        }
    }

    ShownLoader {
        id: timeStr

        shouldBeActive: root.expanded && !root.single
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: root.inset

        sourceComponent: StyledText {
            animate: true
            text: Tr.trMarked(root.modelData.timeStr)
            color: root.critical ? Colours.palette.secondary : Colours.palette.onSurfaceVariant
            font: Tokens.font.body.small
        }

        Behavior on anchors.margins {
            Anim {}
        }
    }

    ShownLoader {
        id: expandedContent

        shouldBeActive: root.expanded
        anchors.top: summary.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: root.inset
        anchors.topMargin: Tokens.spacing.extraSmall

        sourceComponent: ExpandedBody {}

        Behavior on anchors.margins {
            Anim {}
        }
    }

    Behavior on implicitHeight {
        Anim {}
    }

    component ExpandedBody: ColumnLayout {
        readonly property alias body: bodyText

        spacing: Tokens.spacing.medium

        StyledText {
            id: bodyText

            Layout.fillWidth: true
            animate: root.ready
            textFormat: Text.MarkdownText
            text: root.bodyWithoutPictures.replace(/(.)\n(?!\n)/g, "$1\n\n") || Tr.tr("No body here! :/")
            color: root.critical ? Colours.palette.secondary : root.low ? Colours.palette.onSurfaceVariant : Colours.palette.onSurfaceVariant
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere

            onLinkActivated: link => {
                if (/^(?:https?|mailto):/i.test(link) && Qt.openUrlExternally(link))
                    root.linkActivated();
            }
        }

        NotifActions {
            id: actions

            Layout.fillWidth: true
            notif: root.modelData
            buttonColour: root.buttonColour
            choosable: root.sender !== null
        }

        NotifChoices {
            Layout.fillWidth: true
            visible: actions.choosing
            sender: root.sender
            fillColour: actions.fillColour
            textColour: actions.buttonTextColour
        }
    }
}
