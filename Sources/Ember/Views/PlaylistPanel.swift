import SwiftUI

/// Asks for files or folders: for a new playlist, or for more songs in this one.
typealias ChooseFiles = (_ purpose: FilePurpose) -> Void
enum FilePurpose { case replacing, adding }

/// The listener's songs. Click one to play it.
struct PlaylistPanel: View {
    let player: Player
    let chooseFiles: ChooseFiles

    var body: some View {
        let playlist = player.playlist
        VStack(spacing: 0) {
            if playlist.songs.isEmpty {
                empty
            } else {
                header
                Rectangle().fill(Color.line).frame(height: 1)
                list
            }
        }
        .background(Color.panel)
    }

    private var header: some View {
        let playlist = player.playlist, count = playlist.songs.count
        return HStack(spacing: 2) {
            VStack(alignment: .leading, spacing: 0) {
                Text(playlist.name.isEmpty ? "Playlist" : playlist.name).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                Text(count == 1 ? "1 song" : "\(count) songs").font(.system(size: 11)).foregroundStyle(Color.softInk)
            }
            .help(playlist.name)
            Spacer(minLength: 8)
            tool("shuffle", playlist.shuffles ? "Shuffle is on" : "Shuffle", isOn: playlist.shuffles) { playlist.shuffles.toggle() }
            tool(playlist.repeating == .one ? "repeat.1" : "repeat", playlist.repeating.name, isOn: playlist.repeating != .off) {
                playlist.repeating = playlist.repeating.next
            }
            Menu {
                Button("Open Another Folder…") { chooseFiles(.replacing) }
                Button("Add Songs…") { chooseFiles(.adding) }
                Divider()
                Button("Clear Playlist") { player.clearPlaylist() }
            } label: { ToolLabel(symbol: "plus", isOn: false) }
                .menuStyle(.button).buttonStyle(PressableStyle()).menuIndicator(.hidden).fixedSize()
                .help("Open or add songs").accessibilityLabel("Open or add songs")
        }
        .padding(.leading, 14).padding(.trailing, 8)
        .frame(height: 48)
    }

    private func tool(_ symbol: String, _ name: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { ToolLabel(symbol: symbol, isOn: isOn) }
            .buttonStyle(PressableStyle()).help(name).accessibilityLabel(name)
    }

    private var list: some View {
        let playlist = player.playlist
        return ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(playlist.songs.enumerated()), id: \.element.id) { place, song in
                        SongRow(song: song, number: place + 1, isCurrent: song.id == playlist.url, isPlaying: playlist.isPlaying) {
                            // A click on the song that is open pauses it, or carries on.
                            if song.id == playlist.url { player.playOrPause() } else { player.play(song.id) }
                        }
                        .contextMenu {
                            Button("Show in Finder") { player.showInFinder(song.id) }
                            Button("Remove from Playlist") { player.remove(song.id) }
                        }
                        .onAppear { playlist.lookUp(song) }
                    }
                }
                .padding(6)
            }
            .onAppear { if let url = playlist.url { scroll.scrollTo(url, anchor: .center) } }
            .onChange(of: playlist.url) { _, url in if let url { withAnimation(.easeOut(duration: 0.2)) { scroll.scrollTo(url) } } }
        }
    }

    private var empty: some View {
        VStack(spacing: 6) {
            if player.playlist.isReading {
                ProgressView().controlSize(.small)
                Text("Looking for songs…").font(.system(size: 12)).foregroundStyle(Color.softInk)
            } else {
                Image(systemName: "folder").font(.system(size: 26, weight: .light)).foregroundStyle(Color.softInk)
                Text("No songs yet").font(.system(size: 13, weight: .semibold)).padding(.top, 4)
                Text("Choose a folder, and its songs appear here.").font(.system(size: 12)).foregroundStyle(Color.softInk)
                    .multilineTextAlignment(.center)
                TextButton("Choose Folder…") { chooseFiles(.replacing) }.padding(.top, 8)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ToolLabel: View {
    let symbol: String
    let isOn: Bool

    var body: some View {
        Image(systemName: symbol).font(.system(size: 12, weight: .medium))
            .foregroundStyle(isOn ? Color.accentEdge : .softInk)
            .frame(width: 28, height: 28)
            .background(isOn ? Color.accentTint.opacity(0.5) : .clear, in: .rect(cornerRadius: 5))
            .contentShape(.rect)
    }
}

private struct SongRow: View {
    let song: Playlist.Song
    let number: Int
    let isCurrent: Bool
    let isPlaying: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Group {
                    if song.problem != nil {
                        Image(systemName: "exclamationmark.triangle")
                    } else if isHovered {
                        Image(systemName: isCurrent && isPlaying ? "pause.fill" : "play.fill").foregroundStyle(Color.accentEdge)
                    } else if isCurrent {
                        Image(systemName: isPlaying ? "speaker.wave.2.fill" : "speaker.fill").foregroundStyle(Color.accentEdge)
                    } else {
                        Text("\(number)").monospacedDigit().minimumScaleFactor(0.7)
                    }
                }
                .font(.system(size: 11)).foregroundStyle(Color.softInk)
                .frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(song.title).font(.system(size: 12, weight: isCurrent ? .semibold : .regular))
                        .foregroundStyle(isCurrent ? Color.accentEdge : song.problem == nil ? .ink : .softInk)
                    if let detail { Text(detail).font(.system(size: 11)).foregroundStyle(Color.softInk) }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let duration = song.duration {
                    Text(Duration.seconds(duration), format: .time(pattern: duration < 3_600 ? .minuteSecond : .hourMinuteSecond))
                        .font(.system(size: 11)).monospacedDigit().foregroundStyle(Color.softInk)
                }
            }
            .padding(.trailing, 8)
            .frame(height: 40)
            .background(isCurrent ? Color.accentTint.opacity(0.4) : isHovered ? .off.opacity(0.5) : .clear, in: .rect(cornerRadius: 5))
        }
        .buttonStyle(PressableStyle())
        .onHover { isHovered = $0 }
        .help(song.problem ?? song.title)
        .accessibilityLabel(song.title)
        .accessibilityValue([isCurrent ? isPlaying ? "Playing" : "Paused" : nil, detail].compactMap { $0 }.joined(separator: ", "))
    }

    private var detail: String? {
        if song.problem != nil { return "Can't be played" }
        let parts = [song.channels, song.artist].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

private extension Playlist.Repeating {
    var name: String {
        switch self {
        case .off: "Repeat"
        case .all: "Repeating all songs"
        case .one: "Repeating this song"
        }
    }
    var next: Self { self == .off ? .all : self == .all ? .one : .off }
}
