import SurroundCore
import SwiftUI

/// The speakers around the record, seen from above. Click one to turn it off or on, twice to hear it
/// alone.
struct SpeakerRing: View {
    let player: Player
    private static let size: CGFloat = 332

    var body: some View {
        let speakers = player.speakers
        VStack(spacing: 24) {
            ZStack {
                Color.clear.plate(.ring.opacity(0.5), edge: .line, radius: 12).padding(8)
                RoundedRectangle(cornerRadius: 12).strokeBorder(Color.line, style: StrokeStyle(lineWidth: 1, dash: [3, 2])).padding(28)
                Record(artwork: player.artwork, name: player.files.current == nil ? "Show the Music app" : "Show the file in Finder",
                       action: player.showSource)
                ForEach(speakers, id: \.self) { speaker in
                    let name = speaker.name
                    SpeakerButton(speaker: speaker, name: name, state: state(of: speaker), level: player.meter.levels[speaker] ?? 0) {
                        // The first click counts at once, so that nobody has to wait for a second one.
                        player.toggle(speaker)
                        if NSApp.currentEvent?.clickCount == 2 { player.solo(speaker) }
                    }
                    .contextMenu {
                        Button("Hear Only \(name)") { player.solo(speaker) }
                        Button("Test \(name)") { player.testSpeakers([speaker]) }
                    }
                    .position(speaker.place)
                    .transition(.opacity)
                }
            }
            .frame(width: Self.size, height: Self.size)
            .animation(.easeOut(duration: 0.25), value: speakers)

            ListeningRow(player: player)
        }
        .padding(.top, 24).padding(.bottom, 16)
        .frame(maxWidth: .infinity)
        .background(Color.panel)
        .overlay(alignment: .topTrailing) { SizeButton(player: player).padding(8) }
    }

    private func state(of speaker: Speaker) -> SpeakerButton.State {
        if player.activity == .testingSpeakers { return player.testedSpeaker == speaker ? .on : .off }
        if player.mutedSpeakers.contains(speaker) { return .off }
        return player.activity == .playing && player.meter.silent.contains(speaker) ? .unused : .on
    }
}

private struct SpeakerButton: View {
    enum State {
        case on, off
        /// On, but the music sends nothing to it.
        case unused
    }

    let speaker: Speaker
    let name: String
    let state: State
    let level: Double
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                (state == .off ? Icon.muted : speaker.icon).image
                    .frame(width: 40, height: 40)
                    .foregroundStyle(state == .on ? .white : state == .off ? Color.softInk : .brownInk)
                    .plate(state == .on ? .accent : state == .off ? .off : .panel,
                           edge: state == .on ? .accentEdge : state == .off ? .line : .brownLine,
                           radius: 12, dash: state == .unused ? [3, 2] : [])
                    .background { Glow(level: state == .on ? level : 0) }
                Text(name == "Subwoofer" ? "Sub" : name).signText()
                    .foregroundStyle(state == .on ? Color.ink : state == .off ? .softInk : .brownInk)
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .plate(.card, edge: .line, radius: 2)
                    .fixedSize()
            }
        }
        .buttonStyle(PressableStyle())
        .help(help)
        .accessibilityLabel(name)
        .accessibilityValue(state == .on ? "On" : state == .off ? "Off" : "On, no sound in this song")
    }

    private var help: String {
        switch state {
        case .on: "\(name): click to turn off, double-click to hear it alone"
        case .off: "\(name): click to turn on, double-click to hear it alone"
        case .unused: "\(name): this song sends nothing to it right now, so turning it off changes nothing"
        }
    }
}

/// Light behind a speaker, very soft, and a little larger and brighter the louder it plays.
private struct Glow: View {
    let level: Double

    var body: some View {
        // Most music stays in the upper part of the meter; this spreads that part out.
        let strength = level * level
        RadialGradient(stops: [.init(color: .accent.opacity(0.3), location: 0.2), .init(color: .accent.opacity(0.1), location: 0.6),
                               .init(color: .accent.opacity(0), location: 1)],
                       center: .center, startRadius: 0, endRadius: 56)
            .frame(width: 112, height: 112)
            .scaleEffect(0.7 + 0.4 * strength)
            .opacity(strength)
            .allowsHitTesting(false)
    }
}

private extension Speaker {
    var icon: Icon {
        switch self {
        case .center: .speaker
        case .left, .right: .volume
        case .subwoofer: .subwoofer
        case .surroundLeft, .surroundRight, .rearLeft, .rearRight: .surround
        }
    }

    /// The middle of the button with its sign, in the ring.
    var place: CGPoint {
        switch self {
        case .center: CGPoint(x: 166, y: 31)
        case .left: CGPoint(x: 26.5, y: 85)
        case .right: CGPoint(x: 302, y: 85)
        case .surroundLeft: CGPoint(x: 29.5, y: 247)
        case .surroundRight: CGPoint(x: 302, y: 247)
        case .subwoofer: CGPoint(x: 166, y: 301)
        // Only with 7.1, beside the subwoofer.
        case .rearLeft: CGPoint(x: 92, y: 301)
        case .rearRight: CGPoint(x: 240, y: 301)
        }
    }
}
