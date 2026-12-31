// SPDX-License-Identifier: GPL-3.0-or-later
#include "fingerscroll.hpp"

#include <qcoreapplication.h>
#include <qevent.h>
#include <qscopedvaluerollback.h>

namespace caelestia::touchpad {

namespace {

constexpr int PAGE_PER_PIXEL = 5;

bool handingOn = false;

// https://github.com/qt/qtdeclarative/blob/v6.12.1/src/quick/items/qquickflickable.cpp, wheelEvent
bool movesByPixels(const QWheelEvent& wheel) {
    return !wheel.pixelDelta().isNull() && wheel.phase() != Qt::NoScrollPhase && wheel.source() != Qt::MouseEventNotSynthesized;
}

} // namespace

FingerScroll::FingerScroll(QObject* parent)
    : QObject(parent) {
    QCoreApplication::instance()->installEventFilter(this);
}

bool FingerScroll::eventFilter(QObject* watched, QEvent* event) {
    if (handingOn || event->type() != QEvent::Wheel || !watched->isWindowType())
        return false;

    const auto& wheel = *static_cast<QWheelEvent*>(event);
    if (!movesByPixels(wheel))
        return false;

    QWheelEvent further(wheel.position(), wheel.globalPosition(), wheel.pixelDelta() * PAGE_PER_PIXEL, wheel.angleDelta(), wheel.buttons(),
        wheel.modifiers(), wheel.phase(), wheel.inverted(), wheel.source(), wheel.pointingDevice());
    further.setTimestamp(wheel.timestamp());

    const QScopedValueRollback guard(handingOn, true);
    QCoreApplication::sendEvent(watched, &further);
    event->setAccepted(further.isAccepted());
    return true;
}

} // namespace caelestia::touchpad
