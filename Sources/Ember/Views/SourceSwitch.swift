import SwiftUI

extension Player.Source {
    var name: String {
        switch self {
        case .appleMusic: "Apple Music"
        case .files: "My Files"
        }
    }

    var symbol: String {
        switch self {
        case .appleMusic: "music.note"
        case .files: "folder"
        }
    }
}

/// Where the music comes from, always at the top of the player.
struct SourceSwitch: View {
    let player: Player

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Player.Source.allCases, id: \.self) { source in
                let isChosen = player.source == source
                Button { player.use(source) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: source.symbol).font(.system(size: 10, weight: .semibold))
                        Text(source.name).buttonText()
                    }
                    .foregroundStyle(isChosen ? Color.ink : .softInk)
                    .frame(width: 112, height: 24)
                    .background { if isChosen { Color.clear.plate(.card, edge: .line, radius: 5) } }
                }
                .buttonStyle(PressableStyle())
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .padding(2)
        .plate(.off.opacity(0.6), edge: .line, radius: 7)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Play from")
    }
}

/// The first question Ember asks.
struct SourceQuestion: View {
    let player: Player
    let chooseFiles: ChooseFiles

    var body: some View {
        VStack(spacing: 0) {
            Text("What do you want to play?").font(.system(size: 17, weight: .semibold))
            Text("You can switch at the top at any time.").font(.system(size: 13)).foregroundStyle(Color.softInk).padding(.top, 4)
            VStack(spacing: 8) {
                answer(.appleMusic, "Whatever the Music app plays. Dolby Atmos songs arrive in 5.1.") { player.use(.appleMusic) }
                answer(.files, "A folder on this Mac, as a playlist. DTS, Dolby Digital, FLAC and more, in 5.1, 7.1 or stereo.") {
                    player.use(.files)
                    if player.playlist.songs.isEmpty { chooseFiles(.replacing) }
                }
            }
            .padding(.top, 20)
        }
        .padding(.horizontal, 24).padding(.vertical, 28)
    }

    private func answer(_ source: Player.Source, _ detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: source.symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(.white)
                    .frame(width: 40, height: 40).plate(.accent, edge: .accentEdge, radius: 12)
                VStack(alignment: .leading, spacing: 2) {
                    Text(source.name).font(.system(size: 14, weight: .semibold))
                    Text(detail).font(.system(size: 12)).foregroundStyle(Color.softInk)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.softInk)
            }
            .padding(14)
            .plate(.card, edge: .line, radius: 8)
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
    }
}
