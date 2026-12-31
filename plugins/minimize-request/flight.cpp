// SPDX-License-Identifier: GPL-3.0-or-later
// From: https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/desktop/state/WindowFadeout.cpp (BSD-3-Clause)
#define WLR_USE_UNSTABLE

#include "flight.hpp"

#include <hyprland/src/animation/AnimationManager.hpp>
#include <hyprland/src/config/ConfigValue.hpp>
#include <hyprland/src/config/shared/animation/AnimationTree.hpp>
#include <hyprland/src/desktop/state/Fadeout.hpp>
#include <hyprland/src/desktop/state/FadingOutState.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/render/Framebuffer.hpp>
#include <hyprland/src/render/Renderer.hpp>

#include <algorithm>
#include <vector>

using namespace Desktop::View;
using Hyprutils::Animation::SAnimationPropertyConfig;

namespace {
    constexpr float  TIMES_THE_CLOSING = 1.6F;
    constexpr size_t MOST_AT_ONCE      = 6;
    constexpr int    ABOVE_ALL_WINDOWS = 1000000;

    std::vector<PHLWINDOWREF> g_coming;

    CBox fitInto(const CBox& button, const Vector2D& size) {
        const double   SCALE = std::min({button.w / size.x, button.h / size.y, 1.0});
        const Vector2D SMALL = size * SCALE;
        return {button.middle() - SMALL / 2.0, SMALL};
    }

    SP<SAnimationPropertyConfig> timing(const std::string& bezier, float speed) {
        auto config             = makeShared<SAnimationPropertyConfig>();
        config->overridden      = true;
        config->internalBezier  = bezier;
        config->internalSpeed   = speed;
        config->internalEnabled = 1;
        config->pValues         = config;
        return config;
    }

    bool moves(const PHLWINDOW& window) {
        static auto PENABLED = CConfigValue<Config::INTEGER>("animations:enabled");
        const auto  SIZE     = window->size(IGeometric::GEOMETRIC_GOAL);
        return *PENABLED && !window->m_ruleApplicator->noAnim().valueOrDefault() && SIZE.x > 0 && SIZE.y > 0;
    }

    class CFlight final : public Desktop::IFadeout {
      public:
        static SP<CFlight> create(const PHLWINDOW& window, const PHLMONITOR& monitor, SP<Render::IFramebuffer> picture, const CBox& button) {
            const auto CLOSING = Config::animationTree()->getAnimationPropertyConfig("windowsOut")->pValues.lock();
            if (!CLOSING || CLOSING->internalEnabled == 0)
                return nullptr;

            auto       flight = SP<CFlight>(new CFlight());
            const auto POS    = window->position(IGeometric::GEOMETRIC_CURRENT);
            const auto SIZE   = window->size(IGeometric::GEOMETRIC_CURRENT);
            const auto END    = fitInto(button, SIZE);
            const auto SPEED  = CLOSING->internalSpeed * TIMES_THE_CLOSING;

            flight->m_monitor     = monitor;
            flight->m_workspace   = window->m_workspace;
            flight->m_framebuffer = picture;
            flight->m_sourcePos   = POS - monitor->m_position;
            flight->m_sourceSize  = SIZE;
            flight->m_source      = {
                     .type          = Desktop::eFadeoutSource::WINDOW,
                     .workspace     = window->m_workspace,
                     .noScreenShare = window->m_ruleApplicator->noScreenShare().valueOrDefault(),
            };
            flight->m_way     = timing(CLOSING->internalBezier, SPEED);
            flight->m_fadeWay = timing("linear", SPEED);

            Animation::mgr()->createAnimation(POS, flight->m_realPosition, flight->m_way, AVARDAMAGE_NONE);
            Animation::mgr()->createAnimation(SIZE, flight->m_realSize, flight->m_way, AVARDAMAGE_NONE);
            Animation::mgr()->createAnimation(1.F, flight->m_left, flight->m_fadeWay, AVARDAMAGE_NONE);

            const auto DAMAGE = [ref = flight->m_monitor](auto) {
                if (const auto MONITOR = ref.lock())
                    g_pHyprRenderer->damageMonitor(MONITOR);
            };
            flight->m_realPosition->setUpdateCallback(DAMAGE);
            flight->m_realSize->setUpdateCallback(DAMAGE);
            flight->m_left->setUpdateCallback(DAMAGE);

            *flight->m_realPosition = END.pos();
            *flight->m_realSize     = END.size();
            *flight->m_left         = 0.F;
            return flight;
        }

        PHLMONITORREF monitor() const override {
            return m_monitor;
        }

        Desktop::eFadeoutPlane plane() const override {
            const auto WORKSPACE = m_workspace.lock();
            const bool COVERED   = WORKSPACE && Fullscreen::controller()->hasFullscreen(WORKSPACE, true);
            return COVERED ? Desktop::FADEOUT_PLANE_WINDOW_OVER_FULLSCREEN : Desktop::FADEOUT_PLANE_WINDOW_FLOATING;
        }

        int zIndex() const override {
            return ABOVE_ALL_WINDOWS;
        }

        CBox renderBox() const override {
            const auto MONITOR = m_monitor.lock();
            if (!MONITOR)
                return {};
            const Vector2D SCALE = m_realSize->value() / m_sourceSize;
            const Vector2D POS   = (m_realPosition->value() - MONITOR->m_position - m_sourcePos * SCALE) * MONITOR->m_scale;
            return {POS, MONITOR->m_transformedSize * SCALE};
        }

        float alpha() const override {
            return std::min(1.F, m_left->value() * 2.F);
        }

        bool done() const override {
            return !m_left->isBeingAnimated() && !m_realPosition->isBeingAnimated() && !m_realSize->isBeingAnimated();
        }

      private:
        CFlight() = default;

        SP<SAnimationPropertyConfig> m_way;
        SP<SAnimationPropertyConfig> m_fadeWay;
        PHLMONITORREF                m_monitor;
        Vector2D                     m_sourcePos;
        Vector2D                     m_sourceSize;
        PHLANIMVAR<float>            m_left;
    };

    using Animated = PHLANIMVAR<Vector2D>& (CGeometricMovableAnimated::*)();

    void arrived(const PHLWINDOWREF& ref, Animated part) {
        const auto WINDOW = ref.lock();
        if (!WINDOW)
            return;
        ((*WINDOW).*part)()->setConfig(Config::animationTree()->getAnimationPropertyConfig("windowsMove"));
        WINDOW->presentation().setAnimatingIn(false);
    }

    void startAt(const PHLWINDOW& window, Animated part, const Vector2D& start) {
        auto& animated = ((*window).*part)();
        animated->setValueAndWarp(start);
        animated->setConfig(Config::animationTree()->getAnimationPropertyConfig("windowsIn"));
    }

    void tellWhenArrived(const PHLWINDOW& window, Animated part) {
        ((*window).*part)()->setCallbackOnEnd([ref = PHLWINDOWREF{window}, part](auto) { arrived(ref, part); });
    }
}

bool Flight::leave(const PHLWINDOW& window, const CBox& button) {
    const auto MONITOR = window->m_monitor.lock();
    if (!MONITOR || !moves(window) || Desktop::fadingOutState()->fadeouts().size() >= MOST_AT_ONCE)
        return false;

    const auto PICTURE = g_pHyprRenderer->makeSnapshotFB(window);
    const auto FLIGHT  = PICTURE ? CFlight::create(window, MONITOR, PICTURE, button) : nullptr;
    if (!FLIGHT)
        return false;

    Desktop::fadingOutState()->add(FLIGHT);
    return true;
}

bool Flight::come(const PHLWINDOW& window, const CBox& button) {
    if (!moves(window))
        return false;

    const auto POS   = window->position(IGeometric::GEOMETRIC_GOAL);
    const auto SIZE  = window->size(IGeometric::GEOMETRIC_GOAL);
    const auto START = fitInto(button, SIZE);
    auto&      fade  = window->presentation().alpha(WINDOW_ALPHA_FADE);

    startAt(window, &CGeometricMovableAnimated::positionAnimation, START.pos());
    startAt(window, &CGeometricMovableAnimated::sizeAnimation, START.size());
    fade->setValueAndWarp(0.F);
    fade->setConfig(Config::animationTree()->getAnimationPropertyConfig("fadeIn"));
    window->presentation().setAnimatingIn(true);

    window->move(POS);
    window->resize(SIZE);
    *fade = 1.F;

    tellWhenArrived(window, &CGeometricMovableAnimated::positionAnimation);
    tellWhenArrived(window, &CGeometricMovableAnimated::sizeAnimation);
    std::erase_if(g_coming, [&](const PHLWINDOWREF& other) { return other.expired() || other.lock() == window; });
    g_coming.emplace_back(window);
    return true;
}

void Flight::endAll() {
    Desktop::fadingOutState()->clear();
    const auto COMING = g_coming;
    for (const auto& ref : COMING) {
        if (const auto WINDOW = ref.lock()) {
            WINDOW->positionAnimation()->warp();
            WINDOW->sizeAnimation()->warp();
        }
    }
    g_coming.clear();
}
