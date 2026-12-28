/// A song in the Music app.
public struct MusicTrack: Hashable, Sendable {
    public let title: String
    public let artist: String?

    public init(title: String, artist: String?) {
        self.title = title
        self.artist = artist
    }
}

/// How far the Music app is in a song, in seconds.
public struct MusicProgress: Hashable, Sendable {
    public var position: Double
    public let duration: Double

    public init(position: Double, duration: Double) {
        self.position = position
        self.duration = duration
    }
}
