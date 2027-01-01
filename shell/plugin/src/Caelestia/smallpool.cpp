// SPDX-License-Identifier: GPL-3.0-or-later
// Qt makes up to one thread for each core and wakes the one that has waited longest, so a little regular work keeps
// all of them for ever: https://github.com/qt/qtbase/blob/6.12/src/corelib/thread/qthreadpool.cpp (tryStart)
// New: looked at the settings of Qt, none of its variables bounds this pool
#include <algorithm>
#include <qthreadpool.h>

namespace {

constexpr int k_mostAtOnce = 4;

[[gnu::constructor]] void keepPoolSmall() {
    auto* const pool = QThreadPool::globalInstance();
    pool->setMaxThreadCount(std::min(pool->maxThreadCount(), k_mostAtOnce));
}

} // namespace
