#pragma once

#include <qjsonarray.h>
#include <qjsvalue.h>
#include <qlocalsocket.h>
#include <qobject.h>
#include <qpointer.h>
#include <qqmlintegration.h>
#include <qvariant.h>

namespace caelestia::shell::services::hypr {

class HyprExtras : public QObject {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(QVariantMap options READ options NOTIFY optionsChanged)
    Q_PROPERTY(QJsonArray keyboards READ keyboards NOTIFY keyboardsChanged)

public:
    explicit HyprExtras(QObject* parent = nullptr);

    [[nodiscard]] QVariantMap options() const { return m_options; }
    [[nodiscard]] QJsonArray keyboards() const { return m_keyboards; }

    Q_INVOKABLE void message(const QString& message);
    Q_INVOKABLE void batchMessage(const QStringList& messages);
    Q_INVOKABLE void batchRequest(const QStringList& requests, const QJSValue& callback);
    Q_INVOKABLE void applyOptions(const QVariantMap& options);
    Q_INVOKABLE void registerLayerRule(const QVariantMap& rule);
    Q_INVOKABLE void configReloaded();

    Q_INVOKABLE void refreshOptions();
    Q_INVOKABLE void refreshDevices();

signals:
    void optionsChanged();
    void keyboardsChanged();
    void lockKeyChanged(const QString& key, bool on);

private:
    using SocketPtr = QPointer<QLocalSocket>;

    struct SocketState {
        SocketPtr socket;
        quint8 generation = 0;
    };

    QString m_requestSocket;

    QVariantMap m_options;
    QStringList m_layerRules;
    QJsonArray m_keyboards;

    SocketState m_optionsRefresh;
    SocketState m_devicesRefresh;

    void updateKeyboards(const QJsonArray& keyboards);

    void makeSingleRequestJson(
        SocketState& state, const QString& request, const std::function<void(bool, QJsonDocument)>& callback);
    SocketPtr makeRequestJson(const QString& request, const std::function<void(bool, QJsonDocument)>& callback);
    SocketPtr makeRequest(const QString& request, const std::function<void(bool, QByteArray)>& callback);
};

} // namespace caelestia::shell::services::hypr
