#pragma once

#include <qdatetime.h>
#include <qmutex.h>
#include <qobject.h>
#include <qqmlintegration.h>

namespace caelestia::shell {

class Qalculator : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(QString result READ result NOTIFY resultChanged)
    Q_PROPERTY(QString rawResult READ rawResult NOTIFY rawResultChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QDateTime ratesDate READ ratesDate NOTIFY ratesDateChanged)

public:
    explicit Qalculator(QObject* parent = nullptr);

    [[nodiscard]] Q_INVOKABLE static QString eval(const QString& expr, bool printExpr = true);
    Q_INVOKABLE void evalAsync(const QString& expr);

    [[nodiscard]] QString result() const { return m_result; }
    [[nodiscard]] QString rawResult() const { return m_rawResult; }
    [[nodiscard]] bool busy() const { return m_busy; }
    [[nodiscard]] QDateTime ratesDate() const { return m_ratesDate; }

signals:
    void resultChanged();
    void rawResultChanged();
    void busyChanged();
    void ratesDateChanged();

private:
    struct Answer {
        QString formatted;
        QString raw;
        QDateTime ratesDate;
    };

    static QMutex s_calculatorMutex;

    [[nodiscard]] static Answer evaluate(const QString& expr);

    void applyResult(quint64 gen, const Answer& answer);
    void clearResult();
    void setBusy(bool busy);

    QString m_result;
    QString m_rawResult;
    QDateTime m_ratesDate;
    bool m_busy = false;
    quint64 m_generation = 0;
};

} // namespace caelestia::shell
