// muda: the shadow of every window, with a bar or not
// New: hyprbars has none, and Hyprland draws one falloff for all windows
#include "fluent.hpp"

#include <hyprland/src/render/pass/PassElement.hpp>

// The shadow of a focused window is not one falloff: a close one, and a deep one that only
// shows below. Values fitted to captures, see docs/reviews/windows-fidelity.md in muda.
struct SShadowLayer {
    double range, y, inset;
};
static constexpr SShadowLayer SHADOW_NEAR = {40, 8, 0}, SHADOW_DEEP = {44, 60, 44}, SHADOW_UNFOCUSED = {22, 3, 0};
// How far they reach from the frame, the same with and without focus: what a change of focus
// leaves behind is then always painted over. One pixel more for rounding.
static constexpr double SHADOW_SIDE = 41, SHADOW_TOP = 33, SHADOW_BOTTOM = 61;
static_assert([] {
    for (const auto& l : {SHADOW_NEAR, SHADOW_DEEP, SHADOW_UNFOCUSED}) {
        const double GROW = l.range - l.inset;
        if (GROW >= SHADOW_SIDE || GROW - l.y >= SHADOW_TOP || GROW + l.y >= SHADOW_BOTTOM)
            return false;
    }
    return true;
}());

class CFluentShadowPassElement : public IPassElement {
  public:
    PHLWINDOWREF                      window;
    CBox                              box; // monitor-local, logical
    double                            round = 0;
    float                             a     = 1;
    Render::SWindowRenderPresentation presentation;

    std::vector<UP<IPassElement>>     draw(Render::CRenderContext& ctx) override {
        const auto PWINDOW = window.lock();
        if (!PWINDOW)
            return {};
        const auto SCALE   = ctx.m_data.pMonitor->m_scale;
        const bool FOCUSED = Desktop::focusState()->window() == PWINDOW;
        const auto COL     = color(FOCUSED ? g_pGlobalState->config.shadowColor : g_pGlobalState->config.shadowColorInactive);

        if (COL.a <= 0) // shadows switched off
            return {};

        ctx.m_data.currentWindow = window; // cuts the window out of its shadow
        const auto LAYER         = [&](const SShadowLayer& l) {
            const auto GROW = l.range - l.inset;
            const auto BOX  = CBox{box.x - GROW, box.y - GROW + l.y, box.w + 2 * GROW, box.h + 2 * GROW}.scale(SCALE).round();
            if (BOX.w > 2 * l.range * SCALE && BOX.h > 2 * l.range * SCALE)
                g_pHyprOpenGL->renderRoundedShadow(ctx, BOX, std::round(round * SCALE), PWINDOW->presentation().roundingPower(), std::round(l.range * SCALE),
                                                   Config::CGradientValueData{COL}, a, presentation);
        };
        if (FOCUSED) {
            LAYER(SHADOW_DEEP);
            LAYER(SHADOW_NEAR);
        } else
            LAYER(SHADOW_UNFOCUSED);
        ctx.m_data.currentWindow.reset();
        return {};
    }
    bool needsLiveBlur(Render::CRenderContext&) override {
        return false;
    }
    bool needsPrecomputeBlur(Render::CRenderContext&) override {
        return false;
    }
    std::optional<CBox> boundingBox(Render::CRenderContext&) override {
        return box.copy().addExtents({{SHADOW_SIDE, SHADOW_TOP}, {SHADOW_SIDE, SHADOW_BOTTOM}});
    }
    const char* passName() override {
        return "CFluentShadowPassElement";
    }
    ePassElementType type() override {
        return EK_CUSTOM;
    }
};

CFluentShadowDeco::CFluentShadowDeco(PHLWINDOW window) : IHyprWindowDecoration(window), m_window(window) {
    ;
}

static bool drawsShadow() {
    return g_pGlobalState->config.fluent->value() && g_pGlobalState->config.enabled->value();
}

SDecorationPositioningInfo CFluentShadowDeco::getPositioningInfo() {
    SDecorationPositioningInfo info;
    info.policy = DECORATION_POSITION_ABSOLUTE;
    info.edges  = DECORATION_EDGE_BOTTOM | DECORATION_EDGE_LEFT | DECORATION_EDGE_RIGHT | DECORATION_EDGE_TOP;
    if (const auto WINDOW = m_window.lock(); WINDOW && drawsShadow()) { // around the border, and above the bar
        const double BORDER = WINDOW->presentation().borderSize();
        info.desiredExtents = {{SHADOW_SIDE + BORDER, SHADOW_TOP + BORDER + g_pGlobalState->config.barHeight->value()}, {SHADOW_SIDE + BORDER, SHADOW_BOTTOM + BORDER}};
    }
    return info;
}

void CFluentShadowDeco::damageEntire() {
    if (!validMapped(m_window) || !drawsShadow())
        return;
    const auto PWINDOW = m_window.lock();
    CBox       box     = {PWINDOW->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT), PWINDOW->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT)};
    g_pHyprRenderer->damageBox(box.addExtents(getPositioningInfo().desiredExtents));
}

void CFluentShadowDeco::draw(Render::CRenderContext& ctx, PHLMONITOR monitor, const float& a, const Render::SWindowRenderPresentation& presentation) {
    const auto PWINDOW = m_window.lock();
    if (!drawsShadow() || !validMapped(PWINDOW) || !PWINDOW->m_ruleApplicator->decorate().valueOrDefault() || PWINDOW->m_ruleApplicator->noShadow().valueOrDefault())
        return;
    const auto TRAITS = PWINDOW->backend().traits();
    if (TRAITS.overrideRedirect || TRAITS.suggestsNoBorder)
        return;

    const auto R          = PWINDOW->presentation().rounding();
    auto       element    = makeUnique<CFluentShadowPassElement>();
    element->window       = PWINDOW;
    element->box          = g_pDecorationPositioner->getBoxWithIncludedDecos(PWINDOW).translate(presentation.workspaceOffset + presentation.floatingOffset - monitor->m_position);
    element->round        = R > 0 ? R + PWINDOW->presentation().borderSize() : 0;
    element->a            = a;
    element->presentation = presentation;
    Render::IHyprRenderer::addPassElement(ctx, std::move(element));
}
