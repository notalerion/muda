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
