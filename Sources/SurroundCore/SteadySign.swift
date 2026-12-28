/// A yes or no that only changes after the new answer has held for a while, so that something
/// short, like an alert sound, doesn't switch anything.
public struct SteadySign: Sendable {
    public private(set) var isOn = false
    private let onAfter: Duration, offAfter: Duration
    private var changingSince: ContinuousClock.Instant?

    public init(onAfter: Duration, offAfter: Duration) {
        self.onAfter = onAfter
        self.offAfter = offAfter
    }

    /// Call this regularly with the answer of the moment.
    public mutating func note(_ answer: Bool, at now: ContinuousClock.Instant = .now) {
        guard answer != isOn else { return changingSince = nil }
        let since = changingSince ?? now
        changingSince = since
        guard since.duration(to: now) >= (answer ? onAfter : offAfter) else { return }
        isOn = answer
        changingSince = nil
    }
}
