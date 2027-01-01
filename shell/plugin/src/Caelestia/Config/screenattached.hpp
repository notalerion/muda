#pragma once

#include <qqmlparserstatus.h>
#include <qquickattachedpropertypropagator.h>
#include <qquickitem.h>

#include "common.hpp"
#include "rootnodes.hpp"

namespace caelestia::shell::config {

template <typename Self> class ScreenAttached : public QQuickAttachedPropertyPropagator, public QQmlParserStatus {
public:
    [[nodiscard]] QString screen() const { return m_screen; }

    void inheritScreen(const QString& screen) {
        if (screen == m_screen)
            return;

        m_screen = screen;
        m_config = screen.isEmpty() ? nullptr : ConfigSingleton::instance()->forScreen(screen);

        const auto children = attachedChildren();
        for (auto* const child : children) {
            if (auto* const attached = qobject_cast<Self*>(child))
                attached->inheritScreen(screen);
        }
        emit static_cast<Self*>(this)->sourceChanged();
    }

    static Self* qmlAttachedProperties(QObject* object) { return new Self(object); }

    void classBegin() override {}
    void componentComplete() override { m_complete = true; }

protected:
    using QQuickAttachedPropertyPropagator::QQuickAttachedPropertyPropagator;

    void attachedParentChange(QQuickAttachedPropertyPropagator* newParent, QQuickAttachedPropertyPropagator*) override {
        if (const auto* attached = qobject_cast<Self*>(newParent))
            inheritScreen(attached->screen());
    }

    [[nodiscard]] const ConfigRoot* configFor(const char* name) const {
        if (m_config)
            return m_config;
        warnWithoutScreen(name);
        return ConfigSingleton::instance();
    }

    void warnWithoutScreen(const char* name) const {
        const bool mayStillInherit = !m_complete && qobject_cast<QQuickItem*>(parent());
        if (parent() && !mayStillInherit)
            qCWarning(lcConfig, "%s.%s accessed without a screen set on %s", Self::staticMetaObject.className(), name,
                parent()->metaObject()->className());
    }

    bool m_complete = false;
    QString m_screen;
    ConfigRoot* m_config = nullptr;
};

} // namespace caelestia::shell::config
