#include "qalculator.hpp"

#include <qstringlist.h>
#include <qtconcurrentrun.h>

#include <array>
#include <libqalculate/qalculate.h>

#include "util/i18n.hpp"

namespace caelestia::shell {

using Qt::StringLiterals::operator""_s;
using util::i18n::mark;

namespace {

constexpr std::array REACH_BEYOND_A_SUM{ FUNCTION_ID_COMMAND, FUNCTION_ID_EXPORT, FUNCTION_ID_LOAD, FUNCTION_ID_PLOT };

} // namespace

QMutex Qalculator::s_calculatorMutex;

Qalculator::Qalculator(QObject* parent)
    : QObject(parent) {
    if (!CALCULATOR) {
        // Calculator constructor sets the global `calculator` pointer (CALCULATOR macro),
        // but we need to assign it to a var so compiler doesn't flag it as a leak
        static const auto* s_instance = new Calculator();
        Q_UNUSED(s_instance)
    }
}

QString Qalculator::eval(const QString& expr, bool printExpr) {
    if (expr.isEmpty()) {
        return {};
    }

    const auto answer = evaluate(expr);
    return printExpr ? answer.formatted : answer.raw;
}

void Qalculator::evalAsync(const QString& expr) {
    const auto gen = ++m_generation;

    if (expr.isEmpty()) {
        clearResult();
        setBusy(false);
        return;
    }

    setBusy(true);

    QtConcurrent::run([expr] {
        return evaluate(expr);
    }).then(this, [this, gen](const Answer& answer) {
        applyResult(gen, answer);
    });
}

QString Qalculator::result() const {
    return m_result;
}

QString Qalculator::rawResult() const {
    return m_rawResult;
}

bool Qalculator::busy() const {
    return m_busy;
}

QDateTime Qalculator::ratesDate() const {
    return m_ratesDate;
}

Qalculator::Answer Qalculator::evaluate(const QString& expr) {
    const QMutexLocker locker(&s_calculatorMutex);

    // Some 100 ms, so not on the thread that draws. The constructor of Calculator is quick and sets the locale: it stays there
    static const bool s_loaded = [] {
        CALCULATOR->setExchangeRatesWarningEnabled(false); // it would come in place of the first answer; ratesDate says it
        CALCULATOR->loadExchangeRates();
        CALCULATOR->loadGlobalDefinitions();
        CALCULATOR->loadLocalDefinitions();
        for (const int id : REACH_BEYOND_A_SUM) {
            if (auto* const function = CALCULATOR->getFunctionById(id))
                function->setActive(false);
        }
        return true;
    }();
    Q_UNUSED(s_loaded)
    const auto rates = QDateTime::fromSecsSinceEpoch(CALCULATOR->getExchangeRatesTime());

    EvaluationOptions eo;
    const auto wanted = CALCULATOR->unlocalizeExpression(expr.toStdString(), eo.parse_options);
    if (CALCULATOR->hasToExpression(wanted, true, eo))
        eo.mixed_units_conversion = MIXED_UNITS_CONVERSION_NONE;
    PrintOptions po;
    po.interval_display = INTERVAL_DISPLAY_SIGNIFICANT_DIGITS;

    std::string parsed;
    const std::string result = CALCULATOR->calculateAndPrint(wanted, 100, eo, po, &parsed);

    QStringList messages;
    bool hasError = false;
    bool hasWarning = false;
    while (CALCULATOR->message()) {
        const auto* msg = CALCULATOR->message();
        if (!msg->message().empty()) {
            hasError = hasError || msg->type() == MESSAGE_ERROR;
            hasWarning = hasWarning || msg->type() == MESSAGE_WARNING;
            messages << QString::fromStdString(msg->message());
        }
        CALCULATOR->nextMessage();
    }

    if (!messages.isEmpty()) {
        const auto joined = messages.join(u"; "_s);
        if (hasError)
            // TRANSLATORS: %1 = a message from Qalculate, we don't translate it
            return { mark(u"error: %1"_s, { joined }), joined, rates };
        if (hasWarning)
            // TRANSLATORS: %1 = a message from Qalculate, we don't translate it
            return { mark(u"warning: %1"_s, { joined }), joined, rates };
        return { joined, joined, rates };
    }

    return { u"%1 = %2"_s.arg(parsed).arg(result), QString::fromStdString(result), rates };
}

void Qalculator::applyResult(quint64 gen, const Answer& answer) {
    if (gen != m_generation)
        return;

    const auto& [formatted, raw, rates] = answer;

    if (m_ratesDate != rates) {
        m_ratesDate = rates;
        emit ratesDateChanged();
    }

    if (m_result != formatted) {
        m_result = formatted;
        emit resultChanged();
    }
    if (m_rawResult != raw) {
        m_rawResult = raw;
        emit rawResultChanged();
    }

    setBusy(false);
}

void Qalculator::clearResult() {
    if (!m_result.isEmpty()) {
        m_result.clear();
        emit resultChanged();
    }
    if (!m_rawResult.isEmpty()) {
        m_rawResult.clear();
        emit rawResultChanged();
    }
}

void Qalculator::setBusy(bool busy) {
    if (m_busy == busy)
        return;

    m_busy = busy;
    emit busyChanged();
}

} // namespace caelestia::shell
