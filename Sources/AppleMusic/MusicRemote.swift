import AppKit
import SurroundCore

/// What the Music app says it is doing.
public struct MusicStatus: Hashable, Sendable {
    /// The listener lets this app control Music.
    public var isAllowed: Bool
    /// `nil` when Music isn't open or didn't answer.
    public var isPlaying: Bool?
    public var track: MusicTrack?
    /// `nil` for something without a beginning and an end, such as radio.
    public var progress: MusicProgress?

    public init(isAllowed: Bool = true, isPlaying: Bool? = nil, track: MusicTrack? = nil, progress: MusicProgress? = nil) {
        self.isAllowed = isAllowed
        self.isPlaying = isPlaying
        self.track = track
        self.progress = progress
    }
}

public enum MusicCommand: Hashable, Sendable {
    case play, pause, nextTrack, previousTrack
    case seek(to: Double)
}

/// Controls the Music app. macOS asks the listener for permission the first time.
///
/// Everything here runs off the main thread, because it waits for Music to answer.
public enum MusicRemote {
    public static let bundleID = "com.apple.Music"
    private static let track = "pTrk"

    @concurrent public static func status() async -> MusicStatus {
        guard let music = AppleEvent(bundleID: bundleID) else { return MusicStatus() }
        guard music.isAllowed else { return MusicStatus(isAllowed: false) }
        func ofTrack(_ name: String) -> NSAppleEventDescriptor? {
            music.get(AppleEvent.property(name, of: AppleEvent.property(track)))
        }
        var status = MusicStatus()
        status.isPlaying = music.get(AppleEvent.property("pPlS")).map { $0.enumCodeValue == AppleEvent.code("kPSP") }
        status.track = ofTrack("pnam")?.text.map { MusicTrack(title: $0, artist: ofTrack("pArt")?.text) }
        if let position = music.get(AppleEvent.property("pPos"))?.seconds, let duration = ofTrack("pDur")?.seconds, duration > 0 {
            status.progress = MusicProgress(position: min(position, duration), duration: duration)
        }
        return status
    }

    /// The picture of the current song. Music doesn't have one for every song.
    @concurrent public static func artwork() async -> Data? {
        guard let music = AppleEvent(bundleID: bundleID), music.isAllowed else { return nil }
        let picture = AppleEvent.first("cArt", of: AppleEvent.property(track))
        return music.get(AppleEvent.property("pRaw", of: picture))?.data
    }

    @concurrent public static func send(_ command: MusicCommand) async {
        guard let music = AppleEvent(bundleID: bundleID), music.isAllowed else { return }
        switch command {
        case .play: music.command("hook", "Play")
        case .pause: music.command("hook", "Paus")
        case .nextTrack: music.command("hook", "Next")
        // Back to the start of the song, or to the one before if it only just began.
        case .previousTrack: music.command("hook", "Back")
        case .seek(let seconds): music.set(AppleEvent.property("pPos"), to: NSAppleEventDescriptor(double: seconds))
        }
    }
}
