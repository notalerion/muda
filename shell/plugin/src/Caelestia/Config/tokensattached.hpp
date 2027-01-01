#pragma once

#include <qqmlintegration.h>

#include "anim.hpp"
#include "screenattached.hpp"

namespace caelestia::shell::config {

class Tokens : public ScreenAttached<Tokens> {
    Q_OBJECT
    Q_INTERFACES(QQmlParserStatus)
    QML_ELEMENT
    QML_UNCREATABLE("")
    QML_ATTACHED(Tokens)

    Q_PROPERTY(QString screen READ screen WRITE inheritScreen NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::AppearanceRounding* rounding READ rounding NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::AppearanceSteps* spacing READ spacing NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::AppearanceSteps* padding READ padding NOTIFY sourceChanged)
    Q_PROPERTY(
        const caelestia::shell::config::AppearanceTransparency* transparency READ transparency NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::SizeTokens* sizes READ sizes NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::FontTokens* font READ font NOTIFY sourceChanged)
    Q_PROPERTY(const caelestia::shell::config::AnimTokens* anim READ anim CONSTANT)

public:
    explicit Tokens(QObject* parent = nullptr);

    [[nodiscard]] const AppearanceRounding* rounding() const;
    [[nodiscard]] const AppearanceSteps* spacing() const;
    [[nodiscard]] const AppearanceSteps* padding() const;
    [[nodiscard]] static const AppearanceTransparency* transparency();

    [[nodiscard]] const SizeTokens* sizes() const;
    [[nodiscard]] const FontTokens* font() const;
    [[nodiscard]] static const AnimTokens* anim();

    [[nodiscard]] Q_INVOKABLE static caelestia::shell::config::TokensRoot* forScreen(const QString& screen);

    Q_INVOKABLE static void setTextScale(qreal scale);
    Q_INVOKABLE static void setPace(qreal pace);

signals:
    void sourceChanged();
};

} // namespace caelestia::shell::config
