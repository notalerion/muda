// SPDX-License-Identifier: GPL-3.0-or-later
// From: plugins/explorer/explorer.cpp, its part of this subject
#pragma once
#include "look.hpp"

namespace muda {

QString name(const QString &key); // as Windows has it, in English where we have no other
int language(); // column of the table, -1 for any other language
QString neutral(const QString &label);
void rename(QAction *action);

inline QString rootName() { return name(look.disk); }

inline const QUrl homePage(QStringLiteral("recentlyused:/files"));
inline const QUrl pcPage(QStringLiteral("recentlyused:/locations")); // an address that Dolphin can open; the page covers its list

inline bool isPc(const QUrl &url) { return url.scheme() == pcPage.scheme() && url.path().startsWith(pcPage.path()); }
inline bool isHome(const QUrl &url) { return look.explorer && url.scheme() == homePage.scheme() && !isPc(url); }
inline bool isRoot(const QUrl &url) { return url.isLocalFile() && url.path() == "/"; }

inline QString pageName(const QUrl &url) // ours, for the pages and the disk that Dolphin calls otherwise
{
    return isPc(url) ? name("pc") : isHome(url) ? name("home") : isRoot(url) ? rootName() : QString();
}

} // namespace muda
