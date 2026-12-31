// muda: draws the bar, and what lies over the window under it
// New: hyprbars itself draws round buttons with a letter, and none of the plugins of hyprwm draws flat ones.
#include "fluent.hpp"

#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>

static constexpr double     TITLE_GAP = 6, TITLE_END = 8;
static const CHyprColor     WHITE{1, 1, 1, 1};

SBarLook barLook() {
    const auto& cfg = g_pGlobalState->config;
    return {
        .buttonWidth  = std::max(1.0, sc<double>(cfg.buttonWidth->value())),
        .buttonMargin = sc<double>(cfg.buttonMargin->value()),
        .plate        = sc<double>(cfg.buttonPlate->value()),
        .iconSize     = sc<double>(cfg.iconSize->value()),
        .padding      = sc<double>(cfg.contentPadding->value()),
        .titleDrop    = sc<double>(cfg.titleDrop->value()),
        .dotGlyphs    = cfg.dotGlyphs->value(),
    };
}

CHyprColor CHyprBar::fluentBarColor() {
    const auto INACTIVE = color(g_pGlobalState->config.barColorInactive);
    return Desktop::focusState()->window() == m_pWindow || INACTIVE.a == 0 ? color(g_pGlobalState->config.barColor) : INACTIVE;
}

// The red hides what is behind it and gets darker, the grey lets more through
static CHyprColor plateColor(bool close, bool pressed, float a) {
    auto col = color(close ? g_pGlobalState->config.closeHoverColor : g_pGlobalState->config.buttonHoverColor);
    if (pressed && close)
        col = CHyprColor(col.r * 0.9, col.g * 0.9, col.b * 0.9, col.a);
    col.a *= pressed && !close ? a * 0.67F : a;
    return col;
}

// The last button follows the round corner of the window
static void renderPlate(Render::CRenderContext& ctx, const CBox& plate, const CHyprColor& col, double cornerRadius) {
    if (const auto TEX = cornerRadius > 0 ? Pictures::cornerPlate(col, plate.w, std::round(plate.h), cornerRadius) : nullptr; TEX)
        g_pHyprOpenGL->renderTexture(ctx, TEX, plate.copy().round(), {});
    else
        g_pHyprOpenGL->renderRect(ctx, plate, col, {});
}

void CHyprBar::renderFluent(Render::CRenderContext& ctx, const CBox& bar, float scale, float a) {
    const auto  PWINDOW = m_pWindow.lock();
    const auto& cfg     = g_pGlobalState->config;
    const auto  LOOK    = barLook();
    const bool  FOCUSED = Desktop::focusState()->window() == PWINDOW;
    const auto  INK     = FOCUSED ? m_bForcedTitleColor.value_or(color(cfg.textColor)) : color(cfg.textColorInactive);
    // Centred in the caption with its border, rounded up
    const auto  BORDER  = std::round(PWINDOW->presentation().borderSize() * scale);
    const auto  CENTRED = [&](double height) { return bar.y + std::floor((bar.h + BORDER - height) / 2) - BORDER; };

    const auto  COUNT = fluentButtonCount();
    if (!cfg.buttonsOnHover->value() || m_bBarHovered) {
        for (size_t i = 0; i < COUNT; ++i)
            renderFluentButton(ctx, LOOK, i, bar, scale, a, INK, CENTRED);
    }

    double x = LOOK.padding * scale;
    if (!m_szIcon.empty() && LOOK.iconSize > 0) {
        if (const int PX = std::round(LOOK.iconSize * scale); PX != m_iconPixels) {
            m_iconTex    = Pictures::icon(m_szIcon, PX);
            m_iconPixels = PX;
        }
        if (m_iconTex) {
            CBox pos = {bar.x + x, CENTRED(m_iconTex->m_size.y), m_iconTex->m_size.x, m_iconTex->m_size.y};
            g_pHyprOpenGL->renderTexture(ctx, m_iconTex, pos.round(), {.a = a});
            x += (LOOK.iconSize + TITLE_GAP) * scale;
        }
    }

    const int ROOM = bar.w - x - (LOOK.buttonWidth * COUNT + LOOK.buttonMargin + TITLE_END) * scale;
    if (!cfg.barTitleEnabled->value() || ROOM < 1)
        return;
    makeTitle(ROOM, INK, scale);
    if (!m_pTextTex)
        return;
    CBox pos = {bar.x + x, CENTRED(m_pTextTex->m_size.y) + std::round(LOOK.titleDrop * scale), m_pTextTex->m_size.x, m_pTextTex->m_size.y};
    pos.round();
    CRegion clip; // empty: all of it
    if (pos.w > ROOM)
        clip.add(CBox{pos.x, pos.y, sc<double>(ROOM), pos.h});
    g_pHyprOpenGL->renderTexture(ctx, m_pTextTex, pos, {.a = a, .clipRegion = clip});
}

void CHyprBar::renderFluentButton(Render::CRenderContext& ctx, const SBarLook& look, size_t index, const CBox& bar, float scale, float a, const CHyprColor& ink,
                                  const std::function<double(double)>& centred) {
    const auto SHAPE = Pictures::shapeOf(g_pGlobalState->buttons[index].icon);
    if (!SHAPE)
        return;
    const auto PWINDOW = m_pWindow.lock();
    const auto WIDTH = look.buttonWidth * scale, END = bar.x + bar.w - look.buttonMargin * scale;
    const auto RIGHT = std::round(END - WIDTH * index), LEFT = std::round(END - WIDTH * (index + 1));
    const bool CLOSE   = *SHAPE == Pictures::CLOSE;
    const bool HOVERED = m_iFluentHovered == sc<int>(index);
    const bool PRESSED = HOVERED && m_iFluentPressed == sc<int>(index);

    if (HOVERED) {
        const auto COL = plateColor(CLOSE, PRESSED, a);
        if (const auto DISC = std::round(look.plate * scale); DISC > 0)
            g_pHyprOpenGL->renderRect(ctx, CBox{std::round((LEFT + RIGHT - DISC) / 2), centred(DISC), DISC, DISC}, COL, {.round = sc<int>(DISC / 2), .roundingPower = 2.F});
        else
            renderPlate(ctx, {LEFT, bar.y, RIGHT - LEFT, bar.h}, COL, index == 0 ? PWINDOW->presentation().rounding() * scale : 0);
    }

    const bool MAXIMIZED = *SHAPE == Pictures::MAXIMIZE && Fullscreen::controller()->isFullscreen(PWINDOW);
    const auto COL       = !HOVERED ? ink : CLOSE ? WHITE : color(g_pGlobalState->config.textColor);
    const auto TEX       = Pictures::glyph(MAXIMIZED ? Pictures::RESTORE : *SHAPE, look.dotGlyphs, COL, scale);
    if (!TEX)
        return;
    CBox pos = {(LEFT + RIGHT - TEX->m_size.x) / 2, centred(TEX->m_size.y), TEX->m_size.x, TEX->m_size.y};
    if (*SHAPE == Pictures::MINIMIZE && !look.dotGlyphs)
        pos.x += std::round(scale); // the line looks off the middle otherwise
    g_pHyprOpenGL->renderTexture(ctx, TEX, pos.round(), {.a = PRESSED ? a * 0.7F : a});
}

// While the width moves, the text is made once, for the width it is going to, and cut at the
// room there is now. A text that fits stays right for every smaller room it still fits in.
void CHyprBar::makeTitle(int room, const CHyprColor& ink, float scale) {
    using Desktop::View::IGeometric;
    const auto         PWINDOW = m_pWindow.lock();
    const auto&        cfg     = g_pGlobalState->config;
    const std::string& TITLE   = m_forcedTitle ? *m_forcedTitle : PWINDOW->metadata().title();
    const auto         GROWS   = PWINDOW->size(IGeometric::GEOMETRIC_GOAL).x - PWINDOW->size(IGeometric::GEOMETRIC_CURRENT).x;
    const bool         MOVES   = GROWS != 0;
    const int          NEEDED  = std::max(1, room + sc<int>(std::ceil(GROWS * scale)));
    const int          SIZE    = std::round(cfg.barTextSize->value() * scale);
    const uint32_t     INK     = ink.getAsHex();

    const bool         SAME = m_pTextTex && m_titleMade.text == TITLE && m_titleMade.ink == INK && m_titleMade.size == SIZE;
    if (SAME && NEEDED <= m_titleMade.room && (MOVES || m_pTextTex->m_size.x <= room))
        return;
    m_titleMade = {.text = TITLE, .ink = INK, .size = SIZE, .room = NEEDED + (MOVES ? sc<int>(std::ceil(4 * scale)) : 0)}; // the steps of a movement are rounded
    m_pTextTex  = TITLE.empty() ? nullptr : g_pHyprRenderer->renderText(TITLE, ink, SIZE, false, cfg.barTextFont->value(), m_titleMade.room, cfg.barTextWeight->value().m_value);
}

// Hyprland rounds all four corners of the content, also the two under the bar, where the
// bar's colour would show. This decoration draws those two corners again, square.
class CCornerPassElement : public IPassElement {
  public:
    SP<CWLSurfaceResource> surface;
    CBox                   box; // of the content, monitor-local, logical
    double                 size = 0;

    std::vector<UP<IPassElement>> draw(Render::CRenderContext& ctx) override {
        const auto SCALE = ctx.m_data.pMonitor->m_scale;
        const auto TEX   = surface->m_current.texture;
        if (!TEX || !TEX->ok())
            return {};
        const auto BOX  = box.copy().scale(SCALE).round();
        const auto SIDE = std::ceil(size * SCALE);
        CRegion    corners;
        corners.add(CBox{BOX.x, BOX.y, SIDE, SIDE});
        corners.add(CBox{BOX.x + BOX.w - SIDE, BOX.y, SIDE, SIDE});
        g_pHyprOpenGL->renderTexture(ctx, TEX, BOX, {.surface = surface, .clipRegion = corners});
        return {};
    }
    bool needsLiveBlur(Render::CRenderContext&) override {
        return false;
    }
    bool needsPrecomputeBlur(Render::CRenderContext&) override {
        return false;
    }
    std::optional<CBox> boundingBox(Render::CRenderContext&) override {
        return CBox{box.x, box.y, box.w, size};
    }
    const char* passName() override {
        return "CCornerPassElement";
    }
    ePassElementType type() override {
        return EK_CUSTOM;
    }
};

class COwnButtonPassElement : public IPassElement {
  public:
    WP<CHyprBar>                  bar;
    Vector2D                      topRight; // monitor-local, logical
    double                        width = 0;
    float                         a = 1;

    std::vector<UP<IPassElement>> draw(Render::CRenderContext& ctx) override {
        if (bar)
            bar->renderOwnButton(ctx, topRight, ctx.m_data.pMonitor->m_scale, a);
        return {};
    }
    bool needsLiveBlur(Render::CRenderContext&) override {
        return false;
    }
    bool needsPrecomputeBlur(Render::CRenderContext&) override {
        return false;
    }
    std::optional<CBox> boundingBox(Render::CRenderContext&) override {
        return CBox{topRight.x - width, topRight.y, width, 100};
    }
    const char* passName() override {
        return "COwnButtonPassElement";
    }
    ePassElementType type() override {
        return EK_CUSTOM;
    }
};

// The light over a button the client has drawn; the red one hides the sign, so it is drawn again
void CHyprBar::renderOwnButton(Render::CRenderContext& ctx, const Vector2D& topRight, float scale, float a) {
    const auto PWINDOW = m_pWindow.lock();
    if (!PWINDOW || m_iFluentHovered < 0 || (m_ownPressed >= 0 && m_ownPressed != m_iFluentHovered))
        return;
    const bool   CLOSE   = m_iFluentHovered == 0;
    const bool   PRESSED = m_ownPressed == m_iFluentHovered;
    const double WIDTH   = barLook().buttonWidth;
    const auto   RIGHT = std::round((topRight.x - WIDTH * m_iFluentHovered) * scale), LEFT = std::round((topRight.x - WIDTH * (m_iFluentHovered + 1)) * scale);
    const CBox   PLATE = CBox{LEFT, topRight.y * scale, RIGHT - LEFT, m_ownButtonsHeight * scale}.round();
    renderPlate(ctx, PLATE, plateColor(CLOSE, PRESSED, a), CLOSE ? PWINDOW->presentation().rounding() * scale : 0);
    if (!CLOSE)
        return;
    if (const auto TEX = Pictures::glyph(Pictures::CLOSE, barLook().dotGlyphs, WHITE, scale); TEX)
        g_pHyprOpenGL->renderTexture(ctx, TEX, CBox{PLATE.x + (PLATE.w - TEX->m_size.x) / 2, PLATE.y + (PLATE.h - TEX->m_size.y) / 2, TEX->m_size.x, TEX->m_size.y}.round(),
                                     {.a = PRESSED ? a * 0.7F : a});
}

CCornerDeco::CCornerDeco(PHLWINDOW window, SP<CHyprBar> bar) : IHyprWindowDecoration(window), m_window(window), m_bar(bar) {
    ;
}

SDecorationPositioningInfo CCornerDeco::getPositioningInfo() {
    SDecorationPositioningInfo info;
    info.policy = DECORATION_POSITION_ABSOLUTE;
    return info;
}

void CCornerDeco::draw(Render::CRenderContext& ctx, PHLMONITOR monitor, const float& a, const Render::SWindowRenderPresentation& presentation) {
    const auto PWINDOW = m_window.lock();
    if (m_bar && m_bar->m_hidden && m_bar->m_ownButtonsHeight > 0 && m_bar->m_iFluentHovered >= 0 && validMapped(PWINDOW) && g_pGlobalState->config.enabled->value() &&
        g_pGlobalState->config.fluent->value() && g_pGlobalState->config.edges->value()) {
        const auto OWN      = m_bar->ownButtonsBox();
        auto       element  = makeUnique<COwnButtonPassElement>();
        element->bar        = m_bar;
        element->topRight   = Vector2D{OWN.x + OWN.w, OWN.y} + presentation.workspaceOffset + presentation.floatingOffset - monitor->m_position;
        element->width      = OWN.w;
        element->a          = a;
        Render::IHyprRenderer::addPassElement(ctx, std::move(element));
        return;
    }
    if (!g_pGlobalState->config.fluent->value() || !m_bar || !m_bar->visible() || !validMapped(PWINDOW) || a < 1.F)
        return;

    const auto R       = PWINDOW->presentation().rounding();
    const auto SURFACE = PWINDOW->backend().surface();
    const auto SIZE    = PWINDOW->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT);
    if (R <= 0 || !SURFACE || SURFACE->m_current.size != SIZE)
        return;
    // drawing twice only gives the same colour where the content is opaque
    const CRegion TOP{CBox{0, 0, SIZE.x, R}};
    if (!TOP.copy().subtract(SURFACE->m_current.opaque).empty())
        return;

    auto element     = makeUnique<CCornerPassElement>();
    element->surface = SURFACE;
    element->size    = R;
    element->box     = CBox{PWINDOW->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT) + presentation.workspaceOffset + presentation.floatingOffset - monitor->m_position, SIZE};
    Render::IHyprRenderer::addPassElement(ctx, std::move(element));
}
