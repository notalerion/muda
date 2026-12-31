// muda: the pictures of the bar, each made once
// New: hyprbars itself draws round buttons with a letter, and none of the plugins of hyprwm draws flat ones.
#include "fluent.hpp"

#include <array>
#include <cairo/cairo.h>
#include <hyprgraphics/image/Image.hpp>
#include <map>
#include <tuple>

static constexpr double GLYPH = 10, DOT_PITCH = 2;
static constexpr size_t MOST_KEPT = 256; // a colour that is being chosen makes new ones all the time

using ShapeKey = std::tuple<Pictures::eShape, bool, uint32_t, float, int, int>;
using IconKey  = std::pair<std::string, int>;

static std::map<ShapeKey, SP<Render::ITexture>> shapes;
static std::map<IconKey, SP<Render::ITexture>>  icons;

// What cannot be made is remembered too: no second try on every frame
template <typename Key, typename Make>
static SP<Render::ITexture> once(std::map<Key, SP<Render::ITexture>>& made, const Key& key, Make&& make) {
    if (const auto IT = made.find(key); IT != made.end())
        return IT->second;
    if (made.size() >= MOST_KEPT)
        made.clear();
    return made[key] = make();
}

static SP<Render::ITexture> toTexture(cairo_surface_t* surface) {
    cairo_surface_flush(surface);
    auto tex = g_pHyprRenderer->createTexture(surface);
    cairo_surface_destroy(surface);
    return tex;
}

// 10 px glyphs with 1 px lines, drawn at the real scale so they stay sharp
static SP<Render::ITexture> lineGlyph(Pictures::eShape shape, const CHyprColor& col, float scale) {
    const int    PX   = std::round(GLYPH * scale);
    const double LINE = std::max(1.0, std::floor(scale + 0.25)), HALF = LINE / 2;
    auto*        surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, PX, PX);
    auto*        cr      = cairo_create(surface);
    cairo_set_source_rgba(cr, col.r, col.g, col.b, col.a);
    cairo_set_line_width(cr, LINE);

    const auto ROUNDRECT = [&](double x, double y, double w, double h, double r) {
        cairo_new_sub_path(cr);
        cairo_arc(cr, x + w - r, y + r, r, -M_PI_2, 0);
        cairo_arc(cr, x + w - r, y + h - r, r, 0, M_PI_2);
        cairo_arc(cr, x + r, y + h - r, r, M_PI_2, M_PI);
        cairo_arc(cr, x + r, y + r, r, M_PI, 3 * M_PI_2);
        cairo_close_path(cr);
        cairo_stroke(cr);
    };

    if (shape == Pictures::MINIMIZE) {
        cairo_rectangle(cr, 0, std::floor(PX / 2.0), PX, LINE);
        cairo_fill(cr);
    } else if (shape == Pictures::MAXIMIZE)
        ROUNDRECT(HALF, HALF, PX - LINE, PX - LINE, scale);
    else if (shape == Pictures::RESTORE) {
        const double STEP = std::round(2 * scale), SIDE = PX - STEP;
        ROUNDRECT(HALF, STEP + HALF, SIDE - LINE, SIDE - LINE, scale);
        // the window behind: only its top and right edges show
        const double R = 2.5 * scale;
        cairo_move_to(cr, STEP, HALF);
        cairo_arc(cr, PX - HALF - R, HALF + R, R, -M_PI_2, 0);
        cairo_line_to(cr, PX - HALF, PX - STEP);
        cairo_stroke(cr);
    } else { // close
        cairo_move_to(cr, 0, 0);
        cairo_line_to(cr, PX, PX);
        cairo_move_to(cr, PX, 0);
        cairo_line_to(cr, 0, PX);
        cairo_stroke(cr);
    }
    cairo_destroy(cr);
    return toTexture(surface);
}

// The same as a dot matrix: window-close, view-fullscreen, its reverse and window-minimize of the
// dotware set (modules/icons/CREDITS.md, GPL-3.0), at 5x5 dots, in the order of eShape
static constexpr std::array<std::array<const char*, 5>, 4> DOT_SHAPES = {{
    {"#...#", ".#.#.", "..#..", ".#.#.", "#...#"},
    {"##.##", "#...#", ".....", "#...#", "##.##"},
    {".#.#.", "##.##", ".....", "##.##", ".#.#."},
    {".....", ".....", "#####", ".....", "....."},
}};

static SP<Render::ITexture> dotGlyph(Pictures::eShape shape, const CHyprColor& col, float scale) {
    const int PITCH = std::max(2.0, std::round(DOT_PITCH * scale)), DOT = std::max(1, sc<int>(std::floor(PITCH * 0.6)));
    const int PX      = 4 * PITCH + DOT;
    auto*     surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, PX, PX);
    auto*     cr      = cairo_create(surface);
    cairo_set_source_rgba(cr, col.r, col.g, col.b, col.a);
    for (int y = 0; y < 5; ++y) {
        for (int x = 0; x < 5; ++x) {
            if (DOT_SHAPES[shape][y][x] == '#')
                cairo_rectangle(cr, x * PITCH, y * PITCH, DOT, DOT);
        }
    }
    cairo_fill(cr);
    cairo_destroy(cr);
    return toTexture(surface);
}

static SP<Render::ITexture> drawnCornerPlate(const CHyprColor& col, int w, int h, double r) {
    auto* surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, w, h);
    auto* cr      = cairo_create(surface);
    cairo_set_source_rgba(cr, col.r, col.g, col.b, col.a);
    cairo_move_to(cr, 0, 0);
    cairo_arc(cr, w - r, r, r, -M_PI_2, 0);
    cairo_line_to(cr, w, h);
    cairo_line_to(cr, 0, h);
    cairo_fill(cr);
    cairo_destroy(cr);
    return toTexture(surface);
}

static SP<Render::ITexture> readIcon(const std::string& path, int PX) {
    Hyprgraphics::CImage image(path, Vector2D{sc<double>(PX), sc<double>(PX)});
    if (!image.success() || !image.cairoSurface())
        return nullptr;

    const auto SIZE = image.cairoSurface()->size();
    if (SIZE.x < 1 || SIZE.y < 1)
        return nullptr;
    const double FIT     = PX / std::max(SIZE.x, SIZE.y);
    auto*        surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, PX, PX);
    auto*        cr      = cairo_create(surface);
    cairo_translate(cr, (PX - SIZE.x * FIT) / 2, (PX - SIZE.y * FIT) / 2);
    cairo_scale(cr, FIT, FIT);
    cairo_set_source_surface(cr, image.cairoSurface()->cairo(), 0, 0);
    cairo_pattern_set_filter(cairo_get_source(cr), CAIRO_FILTER_BEST);
    cairo_paint(cr);
    cairo_destroy(cr);
    return toTexture(surface);
}

std::optional<Pictures::eShape> Pictures::shapeOf(const std::string& button) {
    if (button == "close")
        return CLOSE;
    if (button == "maximize")
        return MAXIMIZE;
    if (button == "minimize")
        return MINIMIZE;
    return std::nullopt;
}

SP<Render::ITexture> Pictures::glyph(eShape shape, bool dots, const CHyprColor& col, float scale) {
    return once(shapes, ShapeKey{shape, dots, col.getAsHex(), scale, 0, 0}, [&] { return (dots ? dotGlyph : lineGlyph)(shape, col, scale); });
}

SP<Render::ITexture> Pictures::cornerPlate(const CHyprColor& col, int w, int h, float r) {
    return once(shapes, ShapeKey{CORNER_PLATE, false, col.getAsHex(), r, w, h}, [&] { return drawnCornerPlate(col, w, h, r); });
}

SP<Render::ITexture> Pictures::icon(const std::string& path, int px) {
    return once(icons, IconKey{path, px}, [&] { return readIcon(path, px); });
}

void Pictures::forget() {
    shapes.clear();
    icons.clear();
}
