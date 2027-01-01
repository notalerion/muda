// SPDX-License-Identifier: GPL-3.0-or-later
// From: CaptureHost.qml, which had it in itself
import QtQuick
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.components.annotation
import qs.modules.look
import qs.utils

AnnotationWindow {
    id: paper

    required property var capture
    readonly property AnnotationLook plainLook: AnnotationLook {}
    readonly property AnnotationLook styleLook: AnnotationLook {
        soft: false
        ground: Look.windowBg
        bar: Look.bg
        ink: Look.fg
        quietInk: Look.subfg
        plate: Look.cardHover
        button: Look.quiet
        buttonInk: Look.quietFg
        strong: Look.button
        strongInk: Look.buttonFg
        buttonRadius: Look.buttonRadius
        sheetRadius: Look.radius
        words: Qt.font({ family: Look.smallFont, pixelSize: Look.text })
        letters: Qt.font({ family: Look.font, pointSize: Tokens.font.body.medium.pointSize })
        pen: Look.bad
        behindLetters: Look.bg
        pens: [Look.bad, Qt.color("#f5c518"), Qt.color("#2f7de1"), Qt.color("#ffffff"), Qt.color("#000000")]
        grounds: [Look.bg, Look.fg, Qt.color("#f5c518"), Look.bad]
    }

    look: Look.own ? paper.plainLook : paper.styleLook
    onSaved: path => paper.capture.keepPicture(path, kept => {
        if (!paper)
            return;
        if (kept)
            paper.destroy();
        else
            paper.busy = false;
    })
    onCopied: path => {
        CUtils.deleteFile(Paths.address(path));
        paper.destroy();
    }
    onFailed: paper.capture.sayNotDrawn(Tr.tr("The picture could not be saved. Is the disk full?"))
    onUnreadable: {
        paper.capture.sayNotDrawn(Tr.tr("The picture is not there any more"));
        paper.destroy();
    }
    onCancelled: paper.destroy()
    Component.onDestruction: Broom.sweep()
}
