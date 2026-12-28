import SwiftUI

struct TransportButtons: View {
    let player: Player

    var body: some View {
        HStack(spacing: 8) {
            side(.previous, "Previous song") { Task { await player.music.send(.previousTrack) } }
            Button { player.playOrPause() } label: {
                Group {
                    if player.isMusicPlaying { Icon.pause.image } else { Image(systemName: "play.fill").font(.system(size: 16)) }
                }
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .plate(.accent, edge: .accentEdge, radius: 4)
            }
            .buttonStyle(PressableStyle())
            .help(player.isMusicPlaying ? "Pause" : "Play")
            .accessibilityLabel(player.isMusicPlaying ? "Pause" : "Play")
            side(.next, "Next song") { Task { await player.music.send(.nextTrack) } }
        }
    }

    private func side(_ icon: Icon, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            icon.image.foregroundStyle(Color.ink).frame(width: 36, height: 36).plate(.panel, edge: .line, radius: 4)
        }
        .buttonStyle(PressableStyle())
        .disabled(player.music.isPlaying == nil)
        .help(name)
        .accessibilityLabel(name)
    }
}
