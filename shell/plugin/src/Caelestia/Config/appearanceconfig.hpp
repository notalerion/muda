#pragma once

#include <qfont.h>
#include <qstring.h>
#include <qvariantmap.h>

#include "settings/objectnode.hpp"
#include "common.hpp"
#include "tokens.hpp"

namespace caelestia::shell::config {

using Qt::StringLiterals::operator""_s;

#define SCALED_TOKEN(name)                                                                                             \
    Q_PROPERTY(int name READ name NOTIFY valuesChanged)                                                                \
                                                                                                                       \
public:                                                                                                                \
    [[nodiscard]] int name() const {                                                                                   \
        return m_tokens ? scaled(m_tokens->name()) : 0;                                                                \
    }                                                                                                                  \
                                                                                                                       \
private:

class AppearanceRounding : public settings::ObjectNode {
    CONFIG_NODE(AppearanceRounding, settings::ObjectNode)

    CONFIG_PROPERTY(qreal, scale, 1)
    Q_PROPERTY(int full READ full NOTIFY valuesChanged)

    SCALED_TOKEN(extraSmall)
    SCALED_TOKEN(small)
    SCALED_TOKEN(medium)
    SCALED_TOKEN(large)
    SCALED_TOKEN(largeIncreased)
    SCALED_TOKEN(extraLarge)
    SCALED_TOKEN(extraLargeIncreased)
    SCALED_TOKEN(extraExtraLarge)

public:
    void bindTokens(RoundingTokens* tokens);
    [[nodiscard]] int full() const { return m_tokens ? m_tokens->full() : 0; }

signals:
    void valuesChanged();

private:
    [[nodiscard]] int scaled(int value) const { return static_cast<int>(value * m_scale); }

    RoundingTokens* m_tokens = nullptr;
};

class AppearanceSteps : public settings::ObjectNode {
    CONFIG_NODE(AppearanceSteps, settings::ObjectNode)

    CONFIG_PROPERTY(qreal, scale, 1)

    SCALED_TOKEN(extraSmall)
    SCALED_TOKEN(small)
    SCALED_TOKEN(medium)
    SCALED_TOKEN(large)
    SCALED_TOKEN(largeIncreased)
    SCALED_TOKEN(extraLarge)
    SCALED_TOKEN(extraLargeIncreased)
    SCALED_TOKEN(extraExtraLarge)

public:
    void bindTokens(StepTokens* tokens);

signals:
    void valuesChanged();

private:
    [[nodiscard]] int scaled(int value) const { return static_cast<int>(value * m_scale); }

    StepTokens* m_tokens = nullptr;
};

namespace detail {

struct FontConfig {
    QString family = {};
    int size;
    int weight = QFont::Normal;
    bool italic = false;
    QVariantMap vaxes = { { u"ROND"_s, 25 } };
};

} // namespace detail

#define ARG(...) __VA_ARGS__
#define FONT(...) detail::FontConfig __VA_ARGS__
#define FONT_CONFIG(Style, Size, props)                                                                                \
    class FontConfig##Style##Size : public settings::ObjectNode {                                                      \
        CONFIG_NODE(FontConfig##Style##Size, settings::ObjectNode)                                                     \
                                                                                                                       \
        CONFIG_PROPERTY(QString, family, ARG(props).family) /* Empty inherits the style family */                      \
        CONFIG_PROPERTY(int, size, ARG(props).size)                                                                    \
        CONFIG_PROPERTY(int, weight, ARG(props).weight)                                                                \
        CONFIG_PROPERTY(bool, italic, ARG(props).italic)                                                               \
        CONFIG_PROPERTY(QVariantMap, vaxes, ARG(props).vaxes)                                                          \
    };
#define FONT_STYLE(Style, family_, large_, medium_, small_)                                                            \
    FONT_CONFIG(Style, Large, ARG(large_))                                                                             \
    FONT_CONFIG(Style, Medium, ARG(medium_))                                                                           \
    FONT_CONFIG(Style, Small, ARG(small_))                                                                             \
                                                                                                                       \
    class FontStyle##Style : public settings::ObjectNode {                                                             \
        CONFIG_NODE(FontStyle##Style, settings::ObjectNode)                                                            \
                                                                                                                       \
        CONFIG_PROPERTY(QString, family, family_)                                                                      \
        CONFIG_SUBOBJECT(FontConfig##Style##Large, large)                                                              \
        CONFIG_SUBOBJECT(FontConfig##Style##Medium, medium)                                                            \
        CONFIG_SUBOBJECT(FontConfig##Style##Small, small)                                                              \
    };

// clang-format off
FONT_STYLE(Headline, u"GoogleSansFlex"_s,
    FONT({ .size = 32, .weight = QFont::Medium }),
    FONT({ .size = 28, .weight = QFont::Medium }),
    FONT({ .size = 24, .weight = QFont::Medium })
)
FONT_STYLE(Title, u"GoogleSansFlex"_s,
    FONT({ .size = 22, .weight = QFont::Medium }),
    FONT({ .size = 16, .weight = QFont::Medium }),
    FONT({ .size = 14, .weight = QFont::Medium })
)
FONT_STYLE(Body, u"GoogleSansFlex"_s,
    FONT({ .size = 16 }),
    FONT({ .size = 14 }),
    FONT({ .size = 12 })
)
FONT_STYLE(Label, u"GoogleSansFlex"_s,
    FONT({ .size = 14, .weight = QFont::Medium }),
    FONT({ .size = 12, .weight = QFont::Medium }),
    FONT({ .size = 11 })
)
FONT_STYLE(Mono, u"CaskaydiaCove NF"_s,
    FONT({ .size = 16, .vaxes = {} }),
    FONT({ .size = 14, .vaxes = {} }),
    FONT({ .size = 12, .vaxes = {} })
)
// clang-format on

FONT_CONFIG(Icon, ExtraLarge, FONT({ .size = static_cast<int>(48 / 1.33) }))
FONT_CONFIG(Icon, Large, FONT({ .size = static_cast<int>(32 / 1.33) }))
FONT_CONFIG(Icon, Medium, FONT({ .size = static_cast<int>(24 / 1.33) }))
FONT_CONFIG(Icon, Small, FONT({ .size = static_cast<int>(20 / 1.33) }))

class FontStyleIcon : public settings::ObjectNode {
    CONFIG_NODE(FontStyleIcon, settings::ObjectNode)

    CONFIG_PROPERTY(QString, family, u"Material Symbols Rounded"_s)
    CONFIG_SUBOBJECT(FontConfigIconExtraLarge, extraLarge)
    CONFIG_SUBOBJECT(FontConfigIconLarge, large)
    CONFIG_SUBOBJECT(FontConfigIconMedium, medium)
    CONFIG_SUBOBJECT(FontConfigIconSmall, small)
};

#undef ARG
#undef FONT
#undef FONT_CONFIG
#undef FONT_STYLE

class AppearanceFont : public settings::ObjectNode {
    CONFIG_NODE(AppearanceFont, settings::ObjectNode)

    CONFIG_PROPERTY(qreal, scale, 1)
    CONFIG_SUBOBJECT(FontStyleHeadline, headline)
    CONFIG_SUBOBJECT(FontStyleTitle, title)
    CONFIG_SUBOBJECT(FontStyleBody, body)
    CONFIG_SUBOBJECT(FontStyleLabel, label)
    CONFIG_SUBOBJECT(FontStyleMono, mono)
    CONFIG_SUBOBJECT(FontStyleIcon, icon)
    CONFIG_PROPERTY(QString, clock, u"Rubik"_s)
    // Google Sans Flex doesn't play well with unicode symbols apparently, so use Rubik instead
    CONFIG_PROPERTY(QString, workspaces, u"Rubik"_s)
};

class AnimDurations : public settings::ObjectNode {
    CONFIG_NODE(AnimDurations, settings::ObjectNode)

    CONFIG_PROPERTY(qreal, scale, 1)

    SCALED_TOKEN(small)
    SCALED_TOKEN(normal)
    SCALED_TOKEN(large)
    SCALED_TOKEN(extraLarge)
    SCALED_TOKEN(expressiveFastSpatial)
    SCALED_TOKEN(expressiveDefaultSpatial)
    SCALED_TOKEN(expressiveSlowSpatial)
    SCALED_TOKEN(expressiveFastEffects)
    SCALED_TOKEN(expressiveDefaultEffects)
    SCALED_TOKEN(expressiveSlowEffects)

public:
    void bindTokens(AnimDurationTokens* tokens);
    void setPace(qreal pace);

signals:
    void valuesChanged();

private:
    [[nodiscard]] int scaled(int value) const { return static_cast<int>(value * m_scale * m_pace); }

    AnimDurationTokens* m_tokens = nullptr;
    qreal m_pace = 1;
};

#undef SCALED_TOKEN

class AppearanceAnim : public settings::ObjectNode {
    CONFIG_NODE(AppearanceAnim, settings::ObjectNode)

    CONFIG_SUBOBJECT(AnimDurations, durations)
};

class AppearanceTransparency : public settings::ObjectNode {
    CONFIG_NODE(AppearanceTransparency, settings::ObjectNode)

    CONFIG_PROPERTY(bool, enabled, false)
    CONFIG_PROPERTY(qreal, base, 0.85)
    CONFIG_PROPERTY(qreal, layers, 0.4)
    CONFIG_PROPERTY(bool, blurEnabled, true)
};

class AppearanceConfig : public settings::ObjectNode {
    CONFIG_NODE(AppearanceConfig, settings::ObjectNode)

    CONFIG_PROPERTY(qreal, deformScale, 1)
    CONFIG_SUBOBJECT(AppearanceRounding, rounding)
    CONFIG_SUBOBJECT(AppearanceSteps, spacing)
    CONFIG_SUBOBJECT(AppearanceSteps, padding)
    CONFIG_SUBOBJECT(AppearanceFont, font)
    CONFIG_GLOBAL_SUBOBJECT(AppearanceAnim, anim)
    CONFIG_GLOBAL_SUBOBJECT(AppearanceTransparency, transparency)
};

} // namespace caelestia::shell::config
