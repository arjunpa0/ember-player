import AudioToolbox

/// Calls back on the main queue when any of these system-wide properties change.
public final class SystemWatcher {
    private let selectors: [AudioObjectPropertySelector]
    private let block: AudioObjectPropertyListenerBlock

    public init(_ selectors: [AudioObjectPropertySelector], onChange: @escaping @MainActor @Sendable () -> Void) {
        self.selectors = selectors
        block = { _, _ in MainActor.assumeIsolated { onChange() } }
        for selector in selectors {
            var address = AudioObjectPropertyAddress(selector, .global)
            AudioObjectAddPropertyListenerBlock(.system, &address, .main, block)
        }
    }

    deinit {
        for selector in selectors {
            var address = AudioObjectPropertyAddress(selector, .global)
            AudioObjectRemovePropertyListenerBlock(.system, &address, .main, block)
        }
    }
}
