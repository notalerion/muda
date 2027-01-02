#include "colours.hpp"

#include <qloggingcategory.h>

#include <caelestia/config/config.hpp>
#include <caelestia/scheme/smart.hpp>
#include <caelestia/theme/theme.hpp>
#include <caelestia/wallpaper/wallpaper.hpp>

#include <algorithm>
#include <array>
#include <cmath>
#include <numbers>
#include <stdexcept>

#include "config/libconfig.hpp"
#include "config/rootnodes.hpp"
#include "schemehandles.hpp"
#include "wallpapers.hpp"

namespace {

Q_LOGGING_CATEGORY(lcColours, "caelestia.scheme.colours", QtInfoMsg)

} // namespace

namespace caelestia::shell::scheme {

using Qt::StringLiterals::operator""_s;

namespace {

constexpr SmartSchemeOpts k_noSmart{ .mode = false, .flavour = false };

qreal luminance(const QColor& colour) {
    const auto r = static_cast<qreal>(colour.redF());
    const auto g = static_cast<qreal>(colour.greenF());
    const auto b = static_cast<qreal>(colour.blueF());
    if (qFuzzyIsNull(r) && qFuzzyIsNull(g) && qFuzzyIsNull(b))
        return 0;
    return std::sqrt(0.299 * r * r + 0.587 * g * g + 0.114 * b * b);
}

struct LinearRgb {
    qreal r;
    qreal g;
    qreal b;
};

bool inGamut(const LinearRgb& rgb) {
    return rgb.r >= 0 && rgb.r <= 1 && rgb.g >= 0 && rgb.g <= 1 && rgb.b >= 0 && rgb.b <= 1;
}

qreal cube(qreal x) {
    return x * x * x;
}

const std::array<qreal, 256>& srgbToLinearLut() {
    static const std::array<qreal, 256> lut = [] {
        std::array<qreal, 256> t{};
        for (size_t i = 0; i < 256; ++i) {
            const qreal v = static_cast<qreal>(i) / 255.0;
            t[i] = v <= 0.04045 ? v / 12.92 : std::pow((v + 0.055) / 1.055, 2.4);
        }
        return t;
    }();
    return lut;
}

qreal toLinear(qreal v) {
    return v <= 0.04045 ? v / 12.92 : std::pow((v + 0.055) / 1.055, 2.4);
}

qreal fromLinear(qreal v) {
    v = std::clamp(v, 0.0, 1.0);
    return v <= 0.0031308 ? v * 12.92 : 1.055 * std::pow(v, 1 / 2.4) - 0.055;
}

LinearRgb oklabToLinear(qreal l, qreal a, qreal b) {
    const auto lmsL = cube(l + 0.3963377774 * a + 0.2158037573 * b);
    const auto lmsM = cube(l - 0.1055613458 * a - 0.0638541728 * b);
    const auto lmsS = cube(l - 0.0894841775 * a - 1.2914855480 * b);

    return {
        .r = 4.0767416621 * lmsL - 3.3077115913 * lmsM + 0.2309699292 * lmsS,
        .g = -1.2684380046 * lmsL + 2.6097574011 * lmsM - 0.3413193965 * lmsS,
        .b = -0.0041960863 * lmsL - 0.7034186147 * lmsM + 1.7076147010 * lmsS,
    };
}

LinearRgb oklchToLinear(qreal l, qreal c, qreal h) {
    const auto rad = h * std::numbers::pi / 180;
    return oklabToLinear(l, c * std::cos(rad), c * std::sin(rad));
}

QFuture<lib::SchemeData> getSchemeData(
    const std::shared_ptr<lib::Scheme>& scheme, const QString& flavourName, lib::Mode mode) {
    auto flavour = scheme->flavour(flavourName);
    if (!flavour) {
        qCWarning(lcColours) << "Unknown flavour" << flavourName << "for scheme" << scheme->name() << "- using default";
        flavour = scheme->defaultFlavour();
    }

    if (flavour->modes().contains(mode))
        return flavour->data(mode);

    qCWarning(lcColours) << "Unknown mode" << lib::modeName(mode) << "for flavour" << flavourName << "of scheme"
                         << scheme->name() << "- using default";
    return flavour->data(flavour->defaultMode());
}

} // namespace

void connectResolveSchemeUpdates(const QObject* receiver, const std::function<void(bool)>& fn) {
    QObject::connect(Wallpapers::instance(), &Wallpapers::analysisDone, receiver, fn);
    const auto* libConfig = config::LibConfig::instance();
    QObject::connect(libConfig, &config::LibConfig::smartModeChanged, receiver, [fn] {
        fn(false);
    });
    QObject::connect(libConfig, &config::LibConfig::smartFlavourChanged, receiver, [fn] {
        fn(false);
    });
}

QFuture<lib::SchemeData> resolveScheme(
    const QString& scheme, const QString& flavour, lib::Mode mode, SmartSchemeOpts smart, const QColor& seed) {
    if (lib::Scheme::dynamicNames().contains(scheme)) {
        const auto analysis = Wallpapers::instance()->analysis();
        if (seed.isValid() && (analysis.colours.isEmpty() || (!smart.flavour && !smart.mode)))
            return getSchemeData(lib::Scheme::forColour(scheme, seed), flavour, mode);
        if (analysis.colours.isEmpty()) {
            return QtFuture::makeExceptionalFuture<lib::SchemeData>(
                std::make_exception_ptr(std::runtime_error("no colours found in the current wallpaper")));
        }

        const auto choice = lib::smartChoice(analysis);
        return getSchemeData(lib::Scheme::forColour(scheme, seed.isValid() ? seed : analysis.colours.first()),
            smart.flavour ? choice.flavour : flavour, smart.mode ? choice.mode : mode);
    }

    return lib::Scheme::forName(scheme)
        .then([scheme, flavour, mode](const std::shared_ptr<lib::Scheme>& s) {
            if (!s)
                throw std::runtime_error(u"no such scheme: %1"_s.arg(scheme).toStdString());
            return getSchemeData(s, flavour, mode);
        })
        .unwrap();
}

ColourPalette::ColourPalette(QObject* parent)
    : QObject(parent) {}

void ColourPalette::setColours(const lib::SchemeColours& colours) {
    m_colours = colours;
    emit changed();
}

#define GETTER(name, layer)                                                                                            \
    QColor ColourPalette::name() const {                                                                               \
        return m_colours.name;                                                                                         \
    }

CAELESTIA_PALETTE_COLOURS(GETTER)

#undef GETTER

namespace {

qreal brightness(const QColor& c) {
    const auto& lut = srgbToLinearLut();
    return 0.2126 * lut[static_cast<size_t>(std::clamp(c.red(), 0, 255))] +
           0.7152 * lut[static_cast<size_t>(std::clamp(c.green(), 0, 255))] +
           0.0722 * lut[static_cast<size_t>(std::clamp(c.blue(), 0, 255))];
}

qreal contrastLum(qreal a, qreal b) {
    const auto [low, high] = std::minmax(a, b);
    return (high + 0.05) / (low + 0.05);
}

QColor legible(const QColor& colour, const QColor& ground, bool light) {
    const qreal gLum = brightness(ground);
    if (contrastLum(brightness(colour), gLum) >= 7.0)
        return colour;
    const auto lch = Colours::toOklch(colour);
    const qreal baseL = static_cast<qreal>(lch.x());
    const qreal origC = static_cast<qreal>(lch.y());
    const qreal h = static_cast<qreal>(lch.z());
    qreal lo = light ? 0.0 : baseL;
    qreal hi = light ? baseL : 1.0;
    QColor best = Colours::oklch(light ? 0.0 : 1.0, 0.0, h);
    for (int step = 0; step < 9; ++step) {
        const qreal mid = 0.5 * (lo + hi);
        const QColor probe = Colours::oklch(mid, std::min(origC, Colours::maxChroma(mid, h)), h);
        if (contrastLum(brightness(probe), gLum) >= 7.0) {
            best = probe;
            if (light)
                lo = mid;
            else
                hi = mid;
        } else if (light) {
            hi = mid;
        } else {
            lo = mid;
        }
    }
    return best;
}

/// The steps of shell/services/HighContrast.qml
void strengthen(lib::SchemeColours& c, bool light) {
    const QColor ground(light ? "#ffffff" : "#000000");
    const QColor text(light ? "#000000" : "#ffffff");
    const QColor raised(light ? "#e6e6e6" : "#262626");
    const QColor dim(light ? "#262626" : "#e6e6e6");
    const QColor line("#767676");

    c.background = c.surface = c.surfaceDim = c.surfaceContainerLowest = c.surfaceContainerLow = c.surfaceContainer =
        ground;
    c.surfaceBright = c.surfaceContainerHigh = c.surfaceContainerHighest = raised;
    c.onBackground = c.onSurface = c.inverseSurface = text;
    c.onSurfaceVariant = dim;
    c.inverseOnSurface = ground;
    c.outline = c.outlineVariant = line;

#define STRONG_ROLE(role, Role)                                                                                        \
    c.role = legible(QColor(c.role), ground, light);                                                                   \
    c.on##Role = ground;                                                                                               \
    c.role##Container = raised;                                                                                        \
    c.on##Role##Container = text;
    STRONG_ROLE(primary, Primary)
    STRONG_ROLE(secondary, Secondary)
    STRONG_ROLE(tertiary, Tertiary)
    STRONG_ROLE(error, Error)
    STRONG_ROLE(success, Success)
#undef STRONG_ROLE
}

} // namespace

Colours::Colours(QObject* parent)
    : QObject(parent)
    , m_palette(new ColourPalette(this))
    , m_tPalette(new ColourPalette(this))
    , m_watcher(lib::statePath()) {
    connect(&m_watcher, &utils::FileWatcher::changed, this, &Colours::loadState);

    const auto* transparency = config::ConfigSingleton::instance()->appearance()->transparency();
    connect(transparency, &config::AppearanceTransparency::enabledChanged, this, &Colours::updateLayer);
    connect(transparency, &config::AppearanceTransparency::baseChanged, this, &Colours::updateLayer);
    connect(transparency, &config::AppearanceTransparency::layersChanged, this, &Colours::updateLayer);
    connect(Wallpapers::instance(), &Wallpapers::analysisDone, this, &Colours::updateLayer);

    connectResolveSchemeUpdates(this, [this](bool committed) {
        if (committed || !lib::Scheme::dynamicNames().contains(m_state.name))
            return;

        applyState(
            m_state.name, m_state.flavour, m_state.mode, false, caelestia::config::Config::instance().scheme().smart());
    });

    loadState();
    loadSchemes();
}

void Colours::setGrey(bool grey) {
    if (m_grey == grey)
        return;
    m_grey = grey;
    emit greyChanged();
    syncPalette();
}

void Colours::setContrast(bool contrast) {
    if (m_contrast == contrast)
        return;
    m_contrast = contrast;
    emit contrastChanged();
    syncPalette();
    emit layerNeedsUpdateChanged();
}

QString Colours::scheme() const {
    return m_state.name;
}

QString Colours::flavour() const {
    return m_state.flavour;
}

Colours::Mode Colours::mode() const {
    return static_cast<Mode>(m_state.mode);
}

QList<SchemeHandle> Colours::schemes() const {
    return m_schemes;
}

bool Colours::layerNeedsUpdate() {
    return false;
}

void Colours::commit() {
    if (m_committed)
        return;

    theme::Theme(m_state).apply().onFailed(this, [](const std::exception& e) {
        qCWarning(lcColours) << "Failed to apply theme:" << e.what();
    });

    m_committed = true;
    emit committedChanged();
}

void Colours::reset() {
    if (!m_committed)
        loadState();
}

void Colours::setScheme(const QString& scheme, const QString& flavour, bool commit) {
    setState(scheme, flavour, m_state.mode, commit, k_noSmart);
}

void Colours::setMode(Mode mode, bool commit) {
    setState(m_state.name, m_state.flavour, static_cast<lib::Mode>(mode), commit, k_noSmart);
}

QColor Colours::oklch(qreal l, qreal c, qreal h) {
    const auto rgb = oklchToLinear(l, c, h);
    return QColor::fromRgbF(static_cast<float>(fromLinear(rgb.r)), static_cast<float>(fromLinear(rgb.g)),
        static_cast<float>(fromLinear(rgb.b)));
}

QVector3D Colours::toOklch(const QColor& colour) {
    const auto r = toLinear(static_cast<qreal>(colour.redF()));
    const auto g = toLinear(static_cast<qreal>(colour.greenF()));
    const auto b = toLinear(static_cast<qreal>(colour.blueF()));

    const auto lmsL = std::cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    const auto lmsM = std::cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    const auto lmsS = std::cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);

    const auto l = 0.2104542553 * lmsL + 0.7936177850 * lmsM - 0.0040720468 * lmsS;
    const auto a = 1.9779984951 * lmsL - 2.4285922050 * lmsM + 0.4505937099 * lmsS;
    const auto bb = 0.0259040371 * lmsL + 0.7827717662 * lmsM - 0.8086757660 * lmsS;

    const auto c = std::hypot(a, bb);
    auto h = std::atan2(bb, a) * 180 / std::numbers::pi;
    if (h < 0)
        h += 360;

    return { static_cast<float>(l), static_cast<float>(c), static_cast<float>(h) };
}

qreal Colours::maxChroma(qreal l, qreal h) {
    if (l <= 0.0 || l >= 1.0)
        return 0.0;
    const auto rad = h * std::numbers::pi / 180.0;
    const auto ca = std::cos(rad);
    const auto sb = std::sin(rad);
    qreal lo = 0.0;
    qreal hi = 0.4;
    for (int i = 0; i < 20; ++i) {
        const auto mid = 0.5 * (lo + hi);
        if (inGamut(oklabToLinear(l, mid * ca, mid * sb)))
            lo = mid;
        else
            hi = mid;
    }
    return lo;
}

QColor Colours::_layer(const QColor& colour, int layer) const {
    return this->layer(colour, layer);
}

QColor Colours::layer(const QColor& colour, int layer) const {
    const auto* transparency = config::ConfigSingleton::instance()->appearance()->transparency();

    if (m_contrast || !transparency->enabled())
        return colour;

    if (layer == 0) {
        auto result = colour;
        result.setAlphaF(static_cast<float>(transparency->base()));
        return result;
    }

    return alter(colour, transparency->layers(), layer);
}

QColor Colours::alter(const QColor& colour, qreal alpha, int layer) const {
    const auto lum = luminance(colour);
    const auto a = static_cast<float>(alpha);
    if (lum <= 0)
        return QColor::fromRgbF(0, 0, 0, a);

    const auto light = m_state.mode == lib::Mode::Light;
    const auto direction = !light || layer == 1 ? 1.0 : -layer / 2.0;
    const auto strength = light ? 0.2 : 0.3;
    const auto wallBoostLight = layer == 1 ? 3.0 : 1.0;
    const auto wallBoost = light ? wallBoostLight : 2.5;
    const auto* transparency = config::ConfigSingleton::instance()->appearance()->transparency();
    const auto wallLuminance = Wallpapers::instance()->analysis().luminance;
    const auto offset = direction * strength * (1 - transparency->base()) * (1 + wallLuminance * wallBoost);
    const auto scale = (lum + offset) / lum;

    const auto scaled = [scale](float c) -> float {
        return static_cast<float>(std::clamp(static_cast<qreal>(c) * scale, 0.0, 1.0));
    };
    return QColor::fromRgbF(scaled(colour.redF()), scaled(colour.greenF()), scaled(colour.blueF()), a);
}

void Colours::updateLayer() {
    emit layerNeedsUpdateChanged();
    syncTPalette();
}

void Colours::loadState() {
    bool ok;
    wallpaper::currentScheme(&ok).then(this, [this, ok](const lib::SchemeData& data) {
        applyState(data, true);

        if (!ok)
            lib::saveState(data);

        // A new wallpaper writes a scheme made from it
        if (m_seed.isValid() && lib::Scheme::dynamicNames().contains(data.name))
            reseed();
    });
}

void Colours::setSeed(const QColor& seed) {
    if (!seed.isValid() || m_seed == seed)
        return;
    m_seed = seed;
    if (!m_state.name.isEmpty()) // else loadState does it
        reseed();
}

void Colours::clearSeed(const QString& scheme, const QString& flavour) {
    if (!m_seed.isValid())
        return;
    m_seed = {};
    reseed(scheme, flavour);
}

void Colours::reseed(QString scheme, QString flavour) {
    const auto dynamicNames = lib::Scheme::dynamicNames();
    if (scheme.isEmpty()) {
        const bool dynamic = dynamicNames.contains(m_state.name);
        scheme = dynamic ? m_state.name : dynamicNames.first();
        flavour = dynamic ? m_state.flavour : QString();
        // The first flavour is monochrome, which shows nothing of the colour
        if (flavour.isEmpty() || (m_seed.isValid() && flavour == u"monochrome"_s))
            flavour = u"tonalspot"_s;
    }

    resolveScheme(scheme, flavour, m_state.mode, k_noSmart, m_seed)
        .then(this,
            [this, seed = m_seed](const lib::SchemeData& data) {
                // Not the same one again: writing it makes the watcher call loadState
                if (seed != m_seed || (data.name == m_state.name && data.colours.primary == m_state.colours.primary))
                    return;
                applyState(data, false);
                commit();
            })
        .onFailed(this, [](const std::exception& e) {
            qCWarning(lcColours) << "Failed to make a scheme from the accent colour:" << e.what();
        });
}

void Colours::loadSchemes() {
    lib::Scheme::all().then(this, [this](const QList<std::shared_ptr<lib::Scheme>>& schemes) {
        m_schemes.clear();

        const auto dynamicNames = lib::Scheme::dynamicNames();
        for (const auto& name : dynamicNames)
            m_schemes.emplaceBack(*lib::Scheme::forColour(name, Qt::black));
        for (const auto& scheme : schemes)
            m_schemes.emplaceBack(*scheme);

        emit schemesChanged();
    });
}

void Colours::setState(
    const QString& scheme, const QString& flavour, lib::Mode mode, bool commit, SmartSchemeOpts smart) {
    applyState(scheme, flavour, mode, false, smart).then(this, [this, commit] {
        if (commit)
            this->commit();
    });
}

QFuture<void> Colours::applyState(
    const QString& scheme, const QString& flavour, lib::Mode mode, bool committed, SmartSchemeOpts smart) {
    return resolveScheme(scheme, flavour, mode, smart, m_seed)
        .then(this,
            [this, committed](const lib::SchemeData& data) {
                applyState(data, committed);
            })
        .onFailed(this, [](const std::exception& e) {
            qCCritical(lcColours) << "Failed to apply scheme:" << e.what();
        });
}

void Colours::applyState(const lib::SchemeData& data, bool committed) {
    const bool schemeChanged =
        m_state.name != data.name || m_state.flavour != data.flavour || m_state.mode != data.mode;

    m_state = data;
    syncPalette();

    if (schemeChanged)
        emit this->schemeChanged();

    if (committed != m_committed) {
        m_committed = committed;
        emit committedChanged();
    }
}

void Colours::syncPalette() {
    lib::SchemeColours colours = m_state.colours;
    if (m_grey) {
        // Errors keep their red
        const auto grey = [](const QColor& c) {
            QColor out = oklch(toOklch(c).x(), 0, 0);
            out.setAlphaF(c.alphaF());
            return out;
        };
#define GREY_COLOUR(name, l)                                                                                           \
    if (!QByteArrayView(#name).contains("rror"))                                                                       \
        colours.name = grey(QColor(colours.name));
        CAELESTIA_PALETTE_COLOURS(GREY_COLOUR)
#undef GREY_COLOUR
    }
    if (m_contrast)
        strengthen(colours, m_state.mode == lib::Mode::Light);
    m_palette->setColours(colours);
    syncTPalette();
}

void Colours::syncTPalette() {
    const auto& src = palette()->colours();
    lib::SchemeColours colours;

#define LAYER_COLOUR(name, l) colours.name = layer(src.name, l);
    CAELESTIA_PALETTE_COLOURS(LAYER_COLOUR)
#undef LAYER_COLOUR

    m_tPalette->setColours(colours);
}

} // namespace caelestia::shell::scheme
