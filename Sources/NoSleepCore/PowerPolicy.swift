/// Starting or waking on battery never counts as an unplug. Each observed
/// AC-to-battery transition can produce at most one accepted sleep request.
public struct PowerPolicy {
    public enum Action: Equatable {
        case keepAwake
        case allowSleep
        case confirmUnplug
        case requestSleep
    }

    public enum SleepResult: Equatable {
        case accepted
        case cancelled
        case retry

        /// Check both sensors after opening the power-management connection.
        public static func attempt(lidClosed: Bool?, source: PowerSource, sleep: () -> Bool) -> Self {
            if lidClosed == false || source == .ac { return .cancelled }
            guard lidClosed == true, source == .battery else { return .retry }
            return sleep() ? .accepted : .retry
        }
    }

    private enum UnplugState {
        case idle, armed, confirming, requesting
    }
    private var unplug: UnplugState = .idle
    private var attemptsLeft = 0

    public init() {}

    /// Only delayed confirmations consume the budget. Duplicate power
    /// notifications neither exhaust the budget nor extend the delay.
    public mutating func update(
        source: PowerSource, lidClosed: Bool?, tooHot: Bool, confirming: Bool = false
    ) -> Action {
        if source == .ac {
            unplug = .armed
            attemptsLeft = 3
            return tooHot ? .allowSleep : .keepAwake
        }
        guard unplug == .armed || unplug == .confirming else { return .allowSleep }
        if lidClosed == false && (source == .battery || unplug == .confirming) {
            unplug = .idle
            return .allowSleep
        }
        if unplug == .armed {
            guard source == .battery else { return .allowSleep }
            // A missing lid reading isn't evidence that the lid is open.
            unplug = .confirming
            return .confirmUnplug
        }
        guard confirming else { return .confirmUnplug }

        attemptsLeft -= 1
        guard source == .battery, lidClosed == true else {
            return retryConfirmation()
        }
        unplug = .requesting
        return .requestSleep
    }

    /// The caller must release both assertions, then check the lid and power
    /// again immediately before the system call. Only transient failures retry.
    public mutating func finishRequest(
        released: Bool, request: () -> SleepResult
    ) -> Action {
        guard unplug == .requesting else { return .allowSleep }
        if !released || request() == .retry { return retryConfirmation() }
        unplug = .idle
        return .allowSleep
    }

    private mutating func retryConfirmation() -> Action {
        unplug = attemptsLeft > 0 ? .confirming : .idle
        return unplug == .confirming ? .confirmUnplug : .allowSleep
    }
}
