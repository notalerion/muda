// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Vision")
    }
    LinkRow {
        page: root
        visible: Boolean(root.sys?.hasTool("kcm_fonts"))
        external: true
        icon: "text_size"
        title: root.tr("Text size")
        sub: root.tr("Text size and fonts of your apps")
        onOpened: root.sys.openTool("kcm_fonts")
    }
    SwitchRow {
        page: root
        icon: "transparency"
        title: root.tr("Transparency effects")
        sub: root.tr("Make panels see-through")
        on: Boolean(root.sys?.transparency)
        onMoved: v => root.sys.setTransparency(v)
    }
    SwitchRow {
        page: root
        icon: "animation"
        title: root.tr("Animation effects")
        sub: root.tr("Movement of windows")
        on: Boolean(root.sys?.animations)
        onMoved: v => root.sys.setAnimations(v)
    }
    LinkRow {
        page: root
        visible: Boolean(root.sys?.hasTool("kcm_cursortheme"))
        external: true
        icon: "pointer"
        title: root.tr("Mouse pointer and touch")
        sub: root.tr("Pointer theme and size")
        onOpened: root.sys.openTool("kcm_cursortheme")
    }

    Heading {
        page: root
        text: root.tr("Hearing")
    }
    LinkRow {
        page: root
        icon: "volume_up"
        title: root.tr("Audio")
        sub: root.tr("Volume, output device")
        onOpened: root.go(1024, -1)
    }
}
