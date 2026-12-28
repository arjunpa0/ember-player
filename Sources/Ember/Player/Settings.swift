import Foundation
import SurroundCore

/// The listener's choices, kept between launches.
struct Settings {
    let store: UserDefaults

    init(_ store: UserDefaults = .standard) { self.store = store }

    var outputs: OutputPreferences {
        get { store.data(forKey: "outputPreferences").flatMap { try? JSONDecoder().decode(OutputPreferences.self, from: $0) } ?? .init() }
        nonmutating set { store.set(try? JSONEncoder().encode(newValue), forKey: "outputPreferences") }
    }

    /// Get Music's own 5.1 sound where it has any.
    var wantsRealSurround: Bool {
        get { store.object(forKey: "musicSurround") as? Bool ?? true }
        nonmutating set { store.set(newValue, forKey: "musicSurround") }
    }

    /// Play stereo songs from all speakers.
    var spreadsStereo: Bool {
        get { store.object(forKey: "spreadsStereo") as? Bool ?? true }
        nonmutating set { store.set(newValue, forKey: "spreadsStereo") }
    }

    var tracksHead: Bool {
        get { store.bool(forKey: "tracksHead") }
        nonmutating set { store.set(newValue, forKey: "tracksHead") }
    }
}
