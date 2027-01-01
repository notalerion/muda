#include "tokensattached.hpp"

#include "appearanceconfig.hpp"

namespace caelestia::shell::config {

Tokens::Tokens(QObject* parent)
    : ScreenAttached(parent) {
    initialize();
}

const AppearanceRounding* Tokens::rounding() const {
    return configFor("rounding")->appearance()->rounding();
}

const AppearanceSteps* Tokens::spacing() const {
    return configFor("spacing")->appearance()->spacing();
}

const AppearanceSteps* Tokens::padding() const {
    return configFor("padding")->appearance()->padding();
}

const AppearanceTransparency* Tokens::transparency() {
    return ConfigSingleton::instance()->appearance()->transparency(); // Transparency is always global
}

const SizeTokens* Tokens::sizes() const {
    if (m_config)
        return TokensSingleton::instance()->forScreen(m_screen)->sizes();
    warnWithoutScreen("sizes");
    return TokensSingleton::instance()->sizes();
}

const FontTokens* Tokens::font() const {
    return (m_config ? m_config : ConfigSingleton::instance())->fontTokens();
}

const AnimTokens* Tokens::anim() {
    return AnimTokens::instance();
}

TokensRoot* Tokens::forScreen(const QString& screen) {
    return TokensSingleton::instance()->forScreen(screen);
}

void Tokens::setTextScale(qreal scale) {
    FontTokens::setTextScale(scale);
}

void Tokens::setPace(qreal pace) {
    ConfigSingleton::instance()->appearance()->anim()->durations()->setPace(pace);
}

} // namespace caelestia::shell::config
