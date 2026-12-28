/// Something connected to the Mac that can play sound.
public struct OutputDevice: Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public var isHeadphones: Bool
    public let channelCount: Int
    /// Which channel each speaker is wired to, as set up in macOS; empty if it doesn't say.
    public let speakerChannels: [Speaker: Int]
    /// The left and right channels for plain stereo.
    public let stereoChannels: [Int]

    public init(id: String, name: String, isHeadphones: Bool, channelCount: Int,
                speakerChannels: [Speaker: Int] = [:], stereoChannels: [Int] = [0, 1]) {
        self.id = id
        self.name = name
        self.isHeadphones = isHeadphones
        self.channelCount = channelCount
        self.speakerChannels = speakerChannels
        let isValid = stereoChannels.count == 2 && stereoChannels.allSatisfy { 0..<channelCount ~= $0 }
        self.stereoChannels = isValid ? stereoChannels : [0, 1]
    }
}

/// How sound is delivered to a device.
public enum RenderMode: Hashable, Sendable {
    /// Mixed for 5.1, then turned into 3D sound for two ears.
    case spatial
    /// Mixed for 5.1, so that each speaker can be switched, then mixed down to two real ones.
    case mixdown
    /// Each channel goes to a real speaker.
    case speakers(SpeakerLayout)

    /// The layout the engine mixes to.
    public var mixLayout: SpeakerLayout {
        switch self {
        case .spatial, .mixdown: .surround51
        case .speakers(let layout): layout
        }
    }
}

extension OutputDevice {
    /// The Mac's own speakers. Headphones in its socket are a device of their own.
    public var isBuiltInSpeaker: Bool { id == "BuiltInSpeakerDevice" }

    /// The layout to send to this device's speakers.
    ///
    /// Many channels alone don't mean surround speakers: an audio interface has spare outputs
    /// with nothing plugged in. Without a configured layout that fits, use plain stereo.
    public var speakerLayout: SpeakerLayout {
        if channelCount == 1 { return .mono }
        guard speakerChannels.values.allSatisfy({ 0..<channelCount ~= $0 }),
              let layout = SpeakerLayout(speakerChannels.sorted { $0.value < $1.value }.map(\.key)),
              layout.channelCount > 2 else { return .stereo }
        return layout
    }

    /// The device channel for each speaker of `layout`, in the layout's order.
    public func channels(for layout: SpeakerLayout) -> [Int] {
        if layout == .mono { return [0] }
        if layout == .stereo { return stereoChannels }
        return layout.speakers.compactMap { speakerChannels[$0] }
    }

    /// The best mode first; the rest are alternatives the listener can pick.
    public var renderModes: [RenderMode] {
        if isHeadphones { return channelCount >= 2 ? [.spatial, .speakers(.stereo)] : [.speakers(.mono)] }
        let best = speakerLayout
        if best == .stereo { return [.mixdown] }
        return best.channelCount > 2 ? [.speakers(best), .speakers(.stereo)] : [.speakers(best)]
    }
}
