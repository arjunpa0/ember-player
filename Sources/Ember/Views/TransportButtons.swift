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

/// Opens files. While one is open, it also leads back to the Music app.
struct FileButton: View {
    let player: Player
    let chooseFiles: () -> Void

    var body: some View {
        if player.files.current == nil {
            Button(action: chooseFiles) { label }.buttonStyle(PressableStyle()).help("Play your own files: 5.1, 7.1 or stereo").accessibilityLabel("Open files")
        } else {
            Menu {
                Button("Back to Apple Music") { player.closeFile() }
                Divider()
                Button("Open Files…", action: chooseFiles)
                Button("Show in Finder") { player.showSource() }
            } label: { label }
                .menuStyle(.button).buttonStyle(PressableStyle()).menuIndicator(.hidden)
                .help("Your files").accessibilityLabel("Your files")
        }
    }

    private var label: some View {
        Image(systemName: player.files.current == nil ? "folder" : "folder.fill").font(.system(size: 14))
            .foregroundStyle(Color.ink).frame(width: 36, height: 36).plate(.panel, edge: .line, radius: 4)
            .contentShape(.rect)
    }
}
