// muda: flat caption buttons, app icon and focus colours, while plugin:hyprbars:fluent is on.
// New: hyprbars itself draws round buttons with a letter, and none of the plugins of hyprwm draws flat ones.
#pragma once

#include "barDeco.hpp"
#include "globals.hpp"

#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>

using namespace Render::GL;

// What the profile of a style says about its bar, in logical pixels
struct SBarLook {
    double buttonWidth, buttonMargin; // the margin is the free room between the last button and the edge
    double plate;                     // a disc of this size under the pointer. 0: all of the button
    double iconSize;                  // 0: none
    double padding;                   // before the icon or the title
    double titleDrop;
    bool   dotGlyphs;
};

SBarLook             barLook();

inline CHyprColor    color(const SP<Config::Values::CColorValue>& value) {
    return CHyprColor{sc<uint64_t>(value->value())};
}

namespace Fluent {
    void start();
    void stop();
}

namespace Pictures {
    enum eShape : uint8_t {
        CLOSE,
        MAXIMIZE,
        RESTORE,
        MINIMIZE,
        CORNER_PLATE,
    };

    std::optional<eShape>    shapeOf(const std::string& button);
    SP<Render::ITexture>     glyph(eShape shape, bool dots, const CHyprColor& col, float scale);
    SP<Render::ITexture>     cornerPlate(const CHyprColor& col, int w, int h, float r);
    SP<Render::ITexture>     icon(const std::string& path, int px);
    void                     forget();
}

class CPlainPassElement : public IPassElement {
  public:
    bool needsLiveBlur(Render::CRenderContext&) override {
        return false;
    }
    bool needsPrecomputeBlur(Render::CRenderContext&) override {
        return false;
    }
    ePassElementType type() override {
        return EK_CUSTOM;
    }
};

// Lies over or under a window and takes no room
class CPlainDeco : public IHyprWindowDecoration {
  public:
    explicit CPlainDeco(PHLWINDOW window) : IHyprWindowDecoration(window), m_window(window) {}

    SDecorationPositioningInfo getPositioningInfo() override {
        SDecorationPositioningInfo info;
        info.policy = DECORATION_POSITION_ABSOLUTE;
        return info;
    }
    void            onPositioningReply(const SDecorationPositioningReply&) override {}
    void            updateWindow(PHLWINDOW) override {}
    void            damageEntire() override {}
    eDecorationType getDecorationType() override {
        return DECORATION_CUSTOM;
    }
    uint64_t getDecorationFlags() override {
        return DECORATION_NON_SOLID;
    }

  protected:
    PHLWINDOWREF m_window;
};

// fluent.cpp: keeps the content's top corners square under the bar
class CCornerDeco : public CPlainDeco {
  public:
    CCornerDeco(PHLWINDOW window, SP<CHyprBar> bar) : CPlainDeco(window), m_bar(bar) {}

    void             draw(Render::CRenderContext& ctx, PHLMONITOR monitor, const float& a, const Render::SWindowRenderPresentation& presentation) override;
    eDecorationLayer getDecorationLayer() override {
        return DECORATION_LAYER_OVER;
    }
    std::string getDisplayName() override {
        return "Hyprbar corners";
    }

  private:
    WP<CHyprBar> m_bar;
};

// shadow.cpp: the shadow of every window, with a bar or not
class CFluentShadowDeco : public CPlainDeco {
  public:
    using CPlainDeco::CPlainDeco;

    SDecorationPositioningInfo getPositioningInfo() override;
    void                       draw(Render::CRenderContext& ctx, PHLMONITOR monitor, const float& a, const Render::SWindowRenderPresentation& presentation) override;
    void                       damageEntire() override;
    void                       onWindowFocus() override {
        damageEntire();
    }
    eDecorationLayer getDecorationLayer() override {
        return DECORATION_LAYER_BOTTOM;
    }
    std::string getDisplayName() override {
        return "Hyprbar shadow";
    }
};
