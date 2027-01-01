// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at hyprsunset (one strength for all screens, a process), a dark layer (is in every screenshot) and
// decoration:screen_shader (taken by the colour filter)
#pragma once

#include <qobject.h>
#include <qqmlintegration.h>
#include <qvariant.h>

#include <memory>

namespace caelestia::display {

class MatrixManager;

// What the graphics card does to the finished picture of each screen; Hyprland takes it back when this program ends
class ColourMatrix : public QObject {
    Q_OBJECT
    QML_ELEMENT

    // Name of the screen to its light, 0 to 1; one that is missing stays as it is
    Q_PROPERTY(QVariantMap levels READ levels WRITE setLevels NOTIFY levelsChanged)
    // Kelvin for all screens, 0: as it is
    Q_PROPERTY(int warmth READ warmth WRITE setWarmth NOTIFY warmthChanged)
    // Another program has it, or this compositor does not offer it
    Q_PROPERTY(bool refused READ refused NOTIFY refusedChanged)

public:
    explicit ColourMatrix(QObject* parent = nullptr);
    ~ColourMatrix() override;
    Q_DISABLE_COPY_MOVE(ColourMatrix)

    [[nodiscard]] QVariantMap levels() const { return m_levels; }
    void setLevels(const QVariantMap& levels);
    [[nodiscard]] int warmth() const { return m_warmth; }
    void setWarmth(int warmth);
    [[nodiscard]] bool refused() const { return m_refused; }

signals:
    void levelsChanged();
    void warmthChanged();
    void refusedChanged();

private:
    [[nodiscard]] bool changesNothing() const;
    [[nodiscard]] qreal levelOf(const QString& screen) const;
    void take();
    void send();
    void refuse();
    void tryAgain();
    void look();

    QVariantMap m_levels;
    int m_warmth = 0;
    bool m_refused = false;
    int m_triesLeft;
    std::shared_ptr<MatrixManager> m_manager;
};

} // namespace caelestia::display
