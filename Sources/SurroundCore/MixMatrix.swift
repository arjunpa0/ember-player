/// How much of each channel of a recording goes to each speaker.
public struct MixMatrix: Hashable, Sendable {
    public let inputs: Int
    public let output: SpeakerLayout
    /// Row by row: all inputs for the first speaker, then for the second…
    public private(set) var gains: [Float]

    /// Plays a recording made for one layout on another.
    public static func playing(_ recording: SpeakerLayout, on output: SpeakerLayout) -> MixMatrix {
        var matrix = MixMatrix(inputs: recording.channelCount, output: output)
        for (input, speaker) in recording.speakers.enumerated() {
            for share in output.shares(of: speaker) {
                guard let channel = output.channel(of: share.speaker) else { continue }
                matrix.gains[channel * matrix.inputs + input] += share.gain
            }
        }
        return matrix
    }

    private init(inputs: Int, output: SpeakerLayout) {
        self.inputs = inputs
        self.output = output
        gains = Array(repeating: 0, count: inputs * output.channelCount)
    }

    public subscript(output channel: Int, input input: Int) -> Float { gains[channel * inputs + input] }

    /// The gain from an input to a speaker; 0 if the layout doesn't have that speaker.
    public func gain(from input: Int, to speaker: Speaker) -> Float {
        output.channel(of: speaker).map { self[output: $0, input: input] } ?? 0
    }
}

private let minus3dB = Float(0.5).squareRoot()

private extension SpeakerLayout {
    /// Where sound meant for `speaker` goes: to that speaker if it exists, otherwise to the
    /// nearest ones that do. These are the usual rules for playing 5.1 on fewer speakers.
    func shares(of speaker: Speaker) -> [(speaker: Speaker, gain: Float)] {
        if contains(speaker) { return [(speaker, 1)] }
        let nearest: [(speaker: Speaker, gain: Float)] = switch speaker {
        case .rearLeft: [(.surroundLeft, minus3dB)]
        case .rearRight: [(.surroundRight, minus3dB)]
        case .surroundLeft: [(.left, minus3dB)]
        case .surroundRight: [(.right, minus3dB)]
        case .center: [(.left, minus3dB), (.right, minus3dB)]
        case .left, .right: [(.center, 0.5)]
        // An extra for speakers that can play it. The other channels have the song's bass too.
        case .subwoofer: []
        }
        // Ends, because every layout has a left/right pair or a center.
        return nearest.flatMap { near in shares(of: near.speaker).map { ($0.speaker, $0.gain * near.gain) } }
    }
}
