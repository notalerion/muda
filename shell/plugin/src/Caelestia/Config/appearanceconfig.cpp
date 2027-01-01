#include "appearanceconfig.hpp"

namespace caelestia::shell::config {

namespace {

// Helper: connect all changed signals from a token object to a single valuesChanged signal,
// plus connect the local scaleChanged signal.
template <typename Source, typename Target> void connectTokenSignals(Source* source, Target* target) {
    const auto* meta = source->metaObject();

    for (int i = meta->propertyOffset(); i < meta->propertyCount(); ++i) {
        const auto prop = meta->property(i);

        if (prop.hasNotifySignal())
            QObject::connect(source, prop.notifySignal(), target,
                target->metaObject()->method(target->metaObject()->indexOfSignal("valuesChanged()")));
    }

    QObject::connect(target, &Target::scaleChanged, target, &Target::valuesChanged);
}

} // namespace

void AppearanceRounding::bindTokens(RoundingTokens* tokens) {
    m_tokens = tokens;
    connectTokenSignals(tokens, this);
}

void AppearanceSteps::bindTokens(StepTokens* tokens) {
    m_tokens = tokens;
    connectTokenSignals(tokens, this);
}

void AnimDurations::bindTokens(AnimDurationTokens* tokens) {
    m_tokens = tokens;
    connectTokenSignals(tokens, this);
}

void AnimDurations::setPace(qreal pace) {
    if (qFuzzyCompare(1 + m_pace, 1 + pace))
        return;

    m_pace = pace;
    emit valuesChanged();
}

} // namespace caelestia::shell::config
