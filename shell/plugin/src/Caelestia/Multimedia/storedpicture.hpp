// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at QSGTextureReader and QSG_TRANSIENT_IMAGES of Qt; the first keeps the file in memory, the second breaks pictures shown in two windows
#pragma once

#include <qurl.h>

class QQmlEngine;

namespace caelestia::shell::multimedia {

// Address under which an Image shows a stored .ktx without keeping its bytes after the graphics card has them
[[nodiscard]] QUrl storedPicture(QQmlEngine* engine, const QUrl& file);

} // namespace caelestia::shell::multimedia
