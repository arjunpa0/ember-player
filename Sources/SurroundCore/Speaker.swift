/// A speaker position in a room.
public enum Speaker: String, CaseIterable, Sendable {
    case left, right, center, subwoofer
    case surroundLeft, surroundRight
    case rearLeft, rearRight
}

/// The speakers a device has, in channel order.
///
/// Every layout can play sound meant for any other: it always has a left/right pair or a center.
public struct SpeakerLayout: Hashable, Sendable {
    public let speakers: [Speaker]

    /// Fails if a speaker is repeated, or there is neither a left/right pair nor a center.
    public init?(_ speakers: [Speaker]) {
        let set = Set(speakers)
        guard set.count == speakers.count else { return nil }
        guard set.isSuperset(of: [.left, .right]) || set.contains(.center) else { return nil }
        self.speakers = speakers
    }

    private init(known speakers: [Speaker]) { self.speakers = speakers }

    public static let mono = SpeakerLayout(known: [.center])
    public static let stereo = SpeakerLayout(known: [.left, .right])
    public static let surround51 = SpeakerLayout(
        known: [.left, .right, .center, .subwoofer, .surroundLeft, .surroundRight])
    public static let surround71 = SpeakerLayout(
        known: [.left, .right, .center, .subwoofer, .surroundLeft, .surroundRight, .rearLeft, .rearRight])

    public var channelCount: Int { speakers.count }
    public func contains(_ speaker: Speaker) -> Bool { speakers.contains(speaker) }
    public func channel(of speaker: Speaker) -> Int? { speakers.firstIndex(of: speaker) }

    /// Has speakers beside or behind the listener.
    public var hasSurrounds: Bool {
        speakers.contains { [.surroundLeft, .surroundRight, .rearLeft, .rearRight].contains($0) }
    }
}
