// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#pragma once
#include "words.hpp"
#include <KFilePlacesModel>

namespace muda {

void dressMenu(QMenu *menu);
void addDeviceActions(QMenu *menu, const KFilePlacesModel *places, const QModelIndex &at); // short as in Windows 11, the rest behind "Show more options"
void drawRow(const QStyleOptionMenuItem *o, QPainter *p);
QSize rowSize(const QStyleOptionMenuItem *o);

} // namespace muda
