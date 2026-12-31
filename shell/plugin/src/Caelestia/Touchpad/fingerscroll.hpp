// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at WheelHandler and Flickable of Qt 6.12, neither has a factor for pixelDelta
#pragma once

#include <qobject.h>
#include <qqmlintegration.h>

namespace caelestia::touchpad {

// While one exists, two fingers move the pages of this program as far as those of browsers and GTK
class FingerScroll : public QObject {
    Q_OBJECT
    QML_ELEMENT

public:
    explicit FingerScroll(QObject* parent = nullptr);

    bool eventFilter(QObject* watched, QEvent* event) override;
};

} // namespace caelestia::touchpad
