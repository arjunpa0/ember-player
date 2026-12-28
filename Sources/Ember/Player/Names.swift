import SurroundCore

extension Speaker {
    var name: String {
        switch self {
        case .left: "Left"
        case .right: "Right"
        case .center: "Center"
        case .subwoofer: "Subwoofer"
        case .surroundLeft: "Surround left"
        case .surroundRight: "Surround right"
        case .rearLeft: "Rear left"
        case .rearRight: "Rear right"
        }
    }

    /// For the small sign under each speaker.
    var shortName: String {
        switch self {
        case .subwoofer: "Sub"
        case .surroundLeft: "Surr L"
        case .surroundRight: "Surr R"
        case .rearLeft: "Rear L"
        case .rearRight: "Rear R"
        case .left, .right, .center: name
        }
    }
}

extension SpeakerLayout {
    var name: String {
        let known: [(SpeakerLayout, String)] = [(.mono, "Mono"), (.stereo, "Stereo"), (.surround51, "5.1"), (.surround71, "7.1")]
        // Devices list the same speakers in different orders.
        return known.first { Set($0.0.speakers) == Set(speakers) }?.1 ?? "\(channelCount)-speaker"
    }

    /// Around the room, the subwoofer last.
    var testOrder: [Speaker] {
        let round: [Speaker] = [.left, .center, .right, .surroundRight, .rearRight, .rearLeft, .surroundLeft, .subwoofer]
        return round.filter(contains)
    }
}

extension RenderMode {
    var name: String {
        switch self {
        case .spatial: "3D"
        case .mixdown: "Stereo"
        case .speakers(let layout): layout.name
        }
    }
}
