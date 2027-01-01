#pragma once

#include <qlist.h>
#include <qobject.h>
#include <qqmlintegration.h>
#include <qvariantmap.h>

#include "settings/objectnode.hpp"
#include "fontbuilder.hpp"

namespace caelestia::shell::config {

class AppearanceFont;
class FontStyleBase;
class IconFontStyle;

class FontBuilders : public QObject {
    Q_OBJECT
    QML_ANONYMOUS

    Q_PROPERTY(caelestia::shell::config::FontBuilder large READ large NOTIFY buildersChanged FINAL)
    Q_PROPERTY(caelestia::shell::config::FontBuilder medium READ medium NOTIFY buildersChanged FINAL)
    Q_PROPERTY(caelestia::shell::config::FontBuilder small READ small NOTIFY buildersChanged FINAL)

public:
    explicit FontBuilders(const FontStyleBase* style, QObject* parent = nullptr);

    [[nodiscard]] FontBuilder large() const;
    [[nodiscard]] FontBuilder medium() const;
    [[nodiscard]] FontBuilder small() const;

signals:
    void buildersChanged();

protected:
    const FontStyleBase* m_style;
};

class IconFontBuilders : public FontBuilders {
    Q_OBJECT
    QML_ANONYMOUS

    Q_PROPERTY(caelestia::shell::config::FontBuilder extraLarge READ extraLarge NOTIFY buildersChanged FINAL)

public:
    explicit IconFontBuilders(const IconFontStyle* style, QObject* parent = nullptr);

    [[nodiscard]] FontBuilder extraLarge() const;
};

class FontStyleBase : public QObject {
    Q_OBJECT

    Q_PROPERTY(QFont large READ large NOTIFY fontsChanged FINAL)
    Q_PROPERTY(QFont medium READ medium NOTIFY fontsChanged FINAL)
    Q_PROPERTY(QFont small READ small NOTIFY fontsChanged FINAL)

public:
    explicit FontStyleBase(QObject* parent = nullptr);

    virtual void bind(settings::ObjectNode* cfg);
    void setScale(qreal scale);

    [[nodiscard]] QFont large() const { return m_large; }
    [[nodiscard]] QFont medium() const { return m_medium; }
    [[nodiscard]] QFont small() const { return m_small; }

signals:
    void fontsChanged();

protected:
    virtual void rebuild();

    static QFont buildFont(const settings::ObjectNode* cfg, const QString& fallbackFamily, qreal scale);

    settings::ObjectNode* m_cfg = nullptr;
    qreal m_scale = 1;
    QFont m_large;
    QFont m_medium;
    QFont m_small;
};

class FontStyle : public FontStyleBase {
    Q_OBJECT
    QML_ANONYMOUS

    Q_PROPERTY(caelestia::shell::config::FontBuilders* builders READ builders CONSTANT FINAL)

public:
    explicit FontStyle(QObject* parent = nullptr);

    [[nodiscard]] FontBuilders* builders() const { return m_builders; }

private:
    FontBuilders* m_builders;
};

class IconFontStyle : public FontStyleBase {
    Q_OBJECT
    QML_ANONYMOUS

    Q_PROPERTY(QFont extraLarge READ extraLarge NOTIFY fontsChanged FINAL)
    Q_PROPERTY(caelestia::shell::config::IconFontBuilders* builders READ builders CONSTANT FINAL)

public:
    explicit IconFontStyle(QObject* parent = nullptr);

    Q_INVOKABLE caelestia::shell::config::FontBuilder size(int pointSize);

    void bind(settings::ObjectNode* cfg) override;

    [[nodiscard]] QFont extraLarge() const { return m_extraLarge; }
    [[nodiscard]] IconFontBuilders* builders() const { return m_builders; }

protected:
    void rebuild() override;

private:
    QFont m_extraLarge;
    IconFontBuilders* m_builders;
};

class FontTokens : public QObject {
    Q_OBJECT
    QML_ANONYMOUS

    Q_PROPERTY(caelestia::shell::config::FontStyle* headline READ headline CONSTANT FINAL)
    Q_PROPERTY(caelestia::shell::config::FontStyle* title READ title CONSTANT FINAL)
    Q_PROPERTY(caelestia::shell::config::FontStyle* body READ body CONSTANT FINAL)
    Q_PROPERTY(caelestia::shell::config::FontStyle* label READ label CONSTANT FINAL)
    Q_PROPERTY(caelestia::shell::config::FontStyle* mono READ mono CONSTANT FINAL)
    Q_PROPERTY(caelestia::shell::config::IconFontStyle* icon READ icon CONSTANT FINAL)
    Q_PROPERTY(caelestia::shell::config::FontBuilder clock READ clock NOTIFY clockChanged FINAL)
    Q_PROPERTY(QString workspaces READ workspaces NOTIFY workspacesChanged FINAL)

public:
    explicit FontTokens(QObject* parent = nullptr);
    ~FontTokens() override;

    void bindFont(AppearanceFont* font);

    static void setTextScale(qreal scale);

    [[nodiscard]] FontStyle* headline() const { return m_headline; }
    [[nodiscard]] FontStyle* title() const { return m_title; }
    [[nodiscard]] FontStyle* body() const { return m_body; }
    [[nodiscard]] FontStyle* label() const { return m_label; }
    [[nodiscard]] FontStyle* mono() const { return m_mono; }
    [[nodiscard]] IconFontStyle* icon() const { return m_icon; }
    [[nodiscard]] FontBuilder clock() const;
    [[nodiscard]] QString workspaces() const;

signals:
    void clockChanged();
    void workspacesChanged();

private:
    void rebuildClock();
    void rebuildScale();

    static inline qreal s_textScale = 1;
    static inline QList<FontTokens*> s_all;

    AppearanceFont* m_font = nullptr;
    FontStyle* m_headline;
    FontStyle* m_title;
    FontStyle* m_body;
    FontStyle* m_label;
    FontStyle* m_mono;
    IconFontStyle* m_icon;
    QFont m_clock;
};

} // namespace caelestia::shell::config
