import SwiftUI

/// What to listen to, in one click: everything, the voices or the echoes. A stereo song has no such
/// choice, so it says why instead.
struct ListeningRow: View {
    let player: Player

    var body: some View {
        Group {
            if player.activity == .testingSpeakers {
                TextButton("Stop Test") { player.stopTest() }
            } else if player.canChooseListening {
                HStack(spacing: 0) {
                    ForEach(Player.Listening.allCases, id: \.self) { way in
                        choice(way)
                        if way != .echoes { Rectangle().fill(Color.line).frame(width: 1) }
                    }
                }
                .frame(height: 24)
                .plate(.card, edge: .line, radius: 4)
                .fixedSize()
            } else if let reason = player.stereoReason {
                Text(reason).font(.system(size: 11)).foregroundStyle(Color.softInk).lineLimit(1)
            } else {
                TextButton("All Speakers On") { player.turnOnAllSpeakers() }
                    .disabled(player.mutedSpeakers.isDisjoint(with: player.speakers))
            }
        }
        .frame(height: 24)
    }

    private func choice(_ way: Player.Listening) -> some View {
        let isChosen = player.listening == way
        return Button { player.listening = way } label: {
            Text(way.rawValue).buttonText().foregroundStyle(isChosen ? .white : Color.ink)
                .padding(.horizontal, 14).frame(maxHeight: .infinity)
                .background { if isChosen { RoundedRectangle(cornerRadius: 3).fill(Color.accent).padding(1) } }
        }
        .buttonStyle(PressableStyle())
        .help(help(way))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func help(_ way: Player.Listening) -> String {
        switch way {
        case .all: "Every speaker"
        case .voices: "Only the center, where most songs put the singer"
        case .echoes: "Only the speakers beside and behind you: echoes, choirs and wide sounds"
        }
    }
}

/// Switches between the whole player and the small one.
struct SizeButton: View {
    @Bindable var player: Player

    var body: some View {
        let name = player.isCompact ? "Show the speakers" : "Show less"
        Button { player.isCompact.toggle() } label: {
            Image(systemName: player.isCompact ? "chevron.down" : "chevron.up").font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.softInk).frame(width: 24, height: 24)
        }
        .buttonStyle(PressableStyle())
        .help(name)
        .accessibilityLabel(name)
    }
}
