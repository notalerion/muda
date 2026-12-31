// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
// Every private name of Dolphin and KDE that is asked for. What is missing when one is gone: docs/LTS.md
#pragma once
#include <QObject>

namespace muda::dolphin {

inline constexpr const char *MainWindow = "DolphinMainWindow", *View = "DolphinView", *Page = "DolphinViewContainer", *Files = "KItemListContainer",
                            *ContextMenu = "DolphinContextMenu", *RemoveAction = "DolphinRemoveAction", *SearchBar = "Search::Bar",
                            *Crumb = "KDEPrivate::KUrlNavigatorButton";
inline constexpr const char *tabWidget = "tabWidget", *placesDock = "placesDock", *mainToolBar = "mainToolBar", *commandBar = "commandBar",
                            *toggleSearch = "toggle_search";
inline constexpr const char *changeUrl = "changeUrl", *openTab = "openNewTabAndActivate";
inline const char *const urlChanged = SIGNAL(urlChanged(QUrl)), *const selectionChanged = SIGNAL(selectionChanged(KFileItemList)),
                  *const tabCountChanged = SIGNAL(tabCountChanged(int));

} // namespace muda::dolphin
