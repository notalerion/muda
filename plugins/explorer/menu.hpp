// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#pragma once
#include "words.hpp"

namespace muda {

void dressMenu(QMenu *menu); // short as in Windows 11, the rest behind "Show more options"
void drawRow(const QStyleOptionMenuItem *o, QPainter *p);
QSize rowSize(const QStyleOptionMenuItem *o);

} // namespace muda
