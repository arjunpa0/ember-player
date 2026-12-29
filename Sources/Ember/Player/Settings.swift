import Foundation
import SurroundCore

/// The listener's choices, kept between launches.
struct Settings {
    let store: UserDefaults

    init(_ store: UserDefaults = .standard) { self.store = store }

    /// Where the music comes from. `nil` until the listener chose.
    var source: Player.Source? {
        get { store.string(forKey: "source").flatMap(Player.Source.init) }
        nonmutating set { store.set(newValue?.rawValue, forKey: "source") }
    }

    var playlist: SavedPlaylist? {
        get { store.data(forKey: "playlist").flatMap { try? JSONDecoder().decode(SavedPlaylist.self, from: $0) } }
        nonmutating set { store.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "playlist") }
    }
    var shuffles: Bool {
        get { store.bool(forKey: "shuffles") }
        nonmutating set { store.set(newValue, forKey: "shuffles") }
    }
    var repeating: Playlist.Repeating {
        get { store.string(forKey: "repeating").flatMap(Playlist.Repeating.init) ?? .off }
        nonmutating set { store.set(newValue.rawValue, forKey: "repeating") }
    }
    var showsPlaylist: Bool {
        get { store.object(forKey: "showsPlaylist") as? Bool ?? true }
        nonmutating set { store.set(newValue, forKey: "showsPlaylist") }
    }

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

    var boost: Double {
        get { store.double(forKey: "boost") }
        nonmutating set { store.set(newValue, forKey: "boost") }
    }

    /// The speakers that are off, for surround songs and for stereo songs.
    var mutedInSurround: Set<Speaker> {
        get { speakers("mutedInSurround") }
        nonmutating set { store.set(newValue.map(\.rawValue), forKey: "mutedInSurround") }
    }
    var mutedInStereo: Set<Speaker> {
        get { speakers("mutedInStereo") }
        nonmutating set { store.set(newValue.map(\.rawValue), forKey: "mutedInStereo") }
    }
    private func speakers(_ key: String) -> Set<Speaker> { Set((store.stringArray(forKey: key) ?? []).compactMap(Speaker.init)) }

    /// Show only the song and its controls.
    var isCompact: Bool {
        get { store.bool(forKey: "isCompact") }
        nonmutating set { store.set(newValue, forKey: "isCompact") }
    }

    var tracksHead: Bool {
        get { store.bool(forKey: "tracksHead") }
        nonmutating set { store.set(newValue, forKey: "tracksHead") }
    }
}
