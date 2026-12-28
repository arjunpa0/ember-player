import Foundation
import SurroundCore

/// Hears the announcement the Music app makes when its track changes. This needs no permission,
/// but says nothing until the first change.
@MainActor
public final class MusicTrackObserver {
    private let token: any NSObjectProtocol

    public init(onChange: @escaping @MainActor @Sendable (MusicTrack?) -> Void) {
        token = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.Music.playerInfo"), object: nil, queue: .main
        ) { note in
            let info = note.userInfo
            let track = (info?["Name"] as? String).map { MusicTrack(title: $0, artist: info?["Artist"] as? String) }
            MainActor.assumeIsolated { onChange(track) }
        }
    }

    isolated deinit { DistributedNotificationCenter.default().removeObserver(token) }
}
