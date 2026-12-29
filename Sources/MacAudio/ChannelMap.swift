import AudioToolbox
import SurroundCore

/// Where each channel of a recording goes. Recordings come with many channel orders and names; the
/// rest of the app only knows stereo, 5.1 and 7.1.
struct ChannelMap {
    let layout: SpeakerLayout
    /// For each channel of the recording, the channels of `layout` it goes to.
    let sends: [[(channel: Int, gain: Float)]]
    /// What the recording has, such as "5.1". Not always the same as `layout`.
    let name: String

    /// `nil` if the channels aren't speakers, or nobody knows which. `labels` is empty if the file doesn't say.
    init?(_ labels: [AudioChannelLabel], channelCount: Int) {
        guard channelCount > 0 else { return nil }
        let unnamed = [kAudioChannelLabel_Unknown, kAudioChannelLabel_Unused]
        let saysNothing = labels.count != channelCount || labels.allSatisfy { unnamed.contains($0) || $0 >> 16 == 1 }
        guard let labels = saysNothing ? Self.usual[channelCount] : labels else { return nil }

        // With two pairs of surrounds, the one that isn't "direct" stands behind the listener.
        let hasBothPairs = labels.contains(kAudioChannelLabel_LeftSurroundDirect) && labels.contains(kAudioChannelLabel_LeftSurround)
        let hasSides = labels.contains { [kAudioChannelLabel_LeftSurround, kAudioChannelLabel_LeftSurroundDirect].contains($0) }
        let places = labels.map { label -> [(speaker: Speaker, gain: Float)] in
            if hasBothPairs, label == kAudioChannelLabel_LeftSurround { return [(.rearLeft, 1)] }
            if hasBothPairs, label == kAudioChannelLabel_RightSurround { return [(.rearRight, 1)] }
            // 5.1 whose surrounds are called "rear" is ordinary 5.1.
            if !hasSides, label == kAudioChannelLabel_RearSurroundLeft { return [(.surroundLeft, 1)] }
            if !hasSides, label == kAudioChannelLabel_RearSurroundRight { return [(.surroundRight, 1)] }
            if let speaker = Speaker(label: label) { return [(speaker, 1)] }
            return Self.nearest(label)
        }
        let used = Set(places.flatMap { $0.map(\.speaker) })
        guard !used.isEmpty else { return nil }

        if used == [.center] {
            // One channel sounds the same from left and right, and can then be spread like stereo.
            layout = .stereo
            sends = places.map { $0.isEmpty ? [] : [(0, Self.minus3dB), (1, Self.minus3dB)] }
            name = "Mono"
            return
        }
        let chosen: SpeakerLayout = used.isSubset(of: [.left, .right]) ? .stereo
            : used.contains(.rearLeft) || used.contains(.rearRight) ? .surround71 : .surround51
        layout = chosen
        sends = places.map { $0.compactMap { place in chosen.channel(of: place.speaker).map { ($0, place.gain) } } }
        let bass = labels.count { $0 == kAudioChannelLabel_LFEScreen || $0 == kAudioChannelLabel_LFE2 }
        let ears = zip(labels, places).count { label, places in !places.isEmpty && !Self.isBass(label) && Self.above(label).isEmpty }
        name = chosen == .stereo ? "Stereo" : "\(ears).\(bass)"
    }

    private static let minus3dB = Float(0.5).squareRoot()

    private static func isBass(_ label: AudioChannelLabel) -> Bool { label == kAudioChannelLabel_LFEScreen || label == kAudioChannelLabel_LFE2 }

    /// Speakers above the listener, which some names call "top" and others "height".
    private static func above(_ label: AudioChannelLabel) -> [(speaker: Speaker, gain: Float)] {
        switch label {
        case kAudioChannelLabel_VerticalHeightLeft, kAudioChannelLabel_LeftTopFront: [(.left, minus3dB)]
        case kAudioChannelLabel_VerticalHeightRight, kAudioChannelLabel_RightTopFront: [(.right, minus3dB)]
        case kAudioChannelLabel_VerticalHeightCenter, kAudioChannelLabel_CenterTopFront: [(.center, minus3dB)]
        case kAudioChannelLabel_LeftTopMiddle, kAudioChannelLabel_LeftTopRear, kAudioChannelLabel_TopBackLeft: [(.surroundLeft, minus3dB)]
        case kAudioChannelLabel_RightTopMiddle, kAudioChannelLabel_RightTopRear, kAudioChannelLabel_TopBackRight: [(.surroundRight, minus3dB)]
        case kAudioChannelLabel_CenterTopMiddle, kAudioChannelLabel_TopCenterSurround, kAudioChannelLabel_CenterTopRear,
             kAudioChannelLabel_TopBackCenter: [(.surroundLeft, 0.5), (.surroundRight, 0.5)]
        default: []
        }
    }

    /// The nearest speakers for a channel whose own speaker the app doesn't have.
    private static func nearest(_ label: AudioChannelLabel) -> [(speaker: Speaker, gain: Float)] {
        switch label {
        case kAudioChannelLabel_CenterSurround: [(.surroundLeft, minus3dB), (.surroundRight, minus3dB)]
        case kAudioChannelLabel_LeftCenter: [(.left, minus3dB), (.center, minus3dB)]
        case kAudioChannelLabel_RightCenter: [(.right, minus3dB), (.center, minus3dB)]
        case kAudioChannelLabel_LeftWide: [(.left, minus3dB), (.surroundLeft, minus3dB)]
        case kAudioChannelLabel_RightWide: [(.right, minus3dB), (.surroundRight, minus3dB)]
        case kAudioChannelLabel_LFE2: [(.subwoofer, minus3dB)]
        default: above(label)
        }
    }

    /// The order almost every file uses when it doesn't say.
    private static let usual: [Int: [AudioChannelLabel]] = {
        let left = kAudioChannelLabel_Left, right = kAudioChannelLabel_Right, center = kAudioChannelLabel_Center
        let bass = kAudioChannelLabel_LFEScreen, sideLeft = kAudioChannelLabel_LeftSurround, sideRight = kAudioChannelLabel_RightSurround
        return [
            1: [center], 2: [left, right], 3: [left, right, center], 4: [left, right, sideLeft, sideRight],
            5: [left, right, center, sideLeft, sideRight], 6: [left, right, center, bass, sideLeft, sideRight],
            8: [left, right, center, bass, sideLeft, sideRight, kAudioChannelLabel_RearSurroundLeft, kAudioChannelLabel_RearSurroundRight],
        ]
    }()
}
