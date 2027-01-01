#include "configattached.hpp"

namespace caelestia::shell::config {

Config::Config(QObject* parent)
    : ScreenAttached(parent) {
    initialize();
}

ConfigRoot* Config::forScreen(const QString& screen) {
    return ConfigSingleton::instance()->forScreen(screen);
}

} // namespace caelestia::shell::config
