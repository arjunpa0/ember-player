import SwiftUI

struct TransportButtons: View {
    let player: Player

    var body: some View {
        HStack(spacing: 8) {
            side(.previous, "Previous song", isEnabled: player.canGoToPrevious) { player.goToPrevious() }
            Button { player.playOrPause() } label: {
                Group {
                    if player.isPlaying { Icon.pause.image } else { Image(systemName: "play.fill").font(.system(size: 16)) }
                }
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .plate(.accent, edge: .accentEdge, radius: 4)
            }
            .buttonStyle(PressableStyle())
            .disabled(!player.canPlay)
            .help(player.isPlaying ? "Pause" : "Play")
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            side(.next, "Next song", isEnabled: player.canGoToNext) { player.goToNext() }
        }
    }

    private func side(_ icon: Icon, _ name: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            icon.image.foregroundStyle(Color.ink).frame(width: 36, height: 36).plate(.panel, edge: .line, radius: 4)
        }
        .buttonStyle(PressableStyle())
        .disabled(!isEnabled)
        .help(name)
        .accessibilityLabel(name)
    }
}

/// Shows or hides the playlist.
struct PlaylistButton: View {
    @Bindable var player: Player

    var body: some View {
        let name = player.showsPlaylist ? "Hide the playlist" : "Show the playlist"
        Button { player.showsPlaylist.toggle() } label: {
            Image(systemName: "list.bullet").font(.system(size: 14, weight: .medium))
                .foregroundStyle(player.showsPlaylist ? Color.accentEdge : .ink).frame(width: 36, height: 36)
                .plate(player.showsPlaylist ? .accentTint.opacity(0.4) : .panel, edge: player.showsPlaylist ? .accentTintEdge : .line, radius: 4)
        }
        .buttonStyle(PressableStyle())
        .help(name)
        .accessibilityLabel(name)
    }
}
