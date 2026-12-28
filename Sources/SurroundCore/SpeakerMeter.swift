import Foundation

/// What the screen shows about each speaker: how loud it is, and whether the music uses it at all.
public struct SpeakerMeter: Hashable, Sendable {
    /// Loudness, 0…1. Rises at once and falls gently, so it can be followed by eye.
    public private(set) var levels: [Speaker: Double] = [:]
    /// Speakers the music has sent nothing for some seconds, so switching them changes nothing.
    public private(set) var silent: Set<Speaker> = []
    private var quietUpdates: [Speaker: Int] = [:]

    public static let updatesPerSecond = 25
    private static let quietSeconds = 5
    /// The quietest sound that shows, in decibels below full scale.
    private static let range = 48.0

    public init(levels: [Speaker: Double] = [:], silent: Set<Speaker> = []) {
        self.levels = levels
        self.silent = silent
    }

    public mutating func showPeaks(_ peaks: [Float], of speakers: [Speaker]) {
        for (speaker, peak) in zip(speakers, peaks) {
            let decibels = 20 * log10(max(Double(peak), 1e-6))
            let level = min(1, max(0, 1 + decibels / Self.range))
            levels[speaker] = max(level, (levels[speaker] ?? 0) * 0.85)
        }
    }

    /// - Parameter sounding: the speakers that were sent sound since the last time.
    public mutating func noteSound(on sounding: Set<Speaker>, of speakers: [Speaker]) {
        // When everything is silent the music is paused, which says nothing about one speaker.
        guard !sounding.isEmpty else { return }
        for speaker in speakers {
            quietUpdates[speaker] = sounding.contains(speaker) ? 0 : quietUpdates[speaker, default: 0] + 1
        }
        silent = Set(speakers.filter { quietUpdates[$0, default: 0] > Self.quietSeconds * Self.updatesPerSecond })
    }

    /// Nothing is playing. What is known about the song stays.
    public mutating func clearLevels() { levels = [:] }
}
