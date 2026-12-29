import SwiftUI

/// The whole player: the record among its speakers, then the song and the controls. The compact one
/// leaves out the record and Boost. The listener's own files have a playlist beside it, or below the
/// compact one.
struct PlayerView: View {
    let player: Player
    var chooseFiles: ChooseFiles = { _ in }
    static let width: CGFloat = 420

    var body: some View {
        Group {
            if player.source == nil {
                SourceQuestion(player: player, chooseFiles: chooseFiles).frame(width: Self.width)
            } else {
                VStack(spacing: 0) {
                    header
                    Rectangle().fill(Color.line).frame(height: 1)
                    content
                }
            }
        }
        .background(Color.paper)
        .foregroundStyle(Color.ink)
        .tint(.accent)
    }

    private var header: some View {
        SourceSwitch(player: player)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .trailing) { SizeButton(player: player).padding(.trailing, 12) }
            .frame(height: 48)
    }

    @ViewBuilder private var content: some View {
        // An empty one always shows, because it has the button to fill it.
        let showsPlaylist = player.usesFiles && (player.showsPlaylist || player.playlist.songs.isEmpty)
        if player.isCompact {
            VStack(spacing: 0) {
                controls
                if showsPlaylist {
                    Rectangle().fill(Color.line).frame(height: 1)
                    PlaylistPanel(player: player, chooseFiles: chooseFiles).frame(height: 300)
                }
            }
            .frame(width: Self.width)
        } else {
            VStack(spacing: 0) {
                SpeakerRing(player: player)
                Rectangle().fill(Color.line).frame(height: 1)
                controls
            }
            .frame(width: Self.width)
            .padding(.trailing, showsPlaylist ? 281 : 0)
            // As tall as the player, however long the list is.
            .overlay(alignment: .trailing) {
                if showsPlaylist {
                    HStack(spacing: 0) {
                        Rectangle().fill(Color.line).frame(width: 1)
                        PlaylistPanel(player: player, chooseFiles: chooseFiles).frame(width: 280)
                    }
                }
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                SongHeader(player: player)
                SeekBar(position: player.progress?.position ?? 0, duration: player.progress?.duration, seek: player.seek)
            }
            if let notice = player.notice { NoticeView(notice: notice, apply: player.apply) }
            HStack(spacing: 8) {
                TransportButtons(player: player)
                if player.usesFiles, !player.playlist.songs.isEmpty { PlaylistButton(player: player) }
                Spacer(minLength: 8)
                OutputButton(player: player)
            }
            .padding(.top, 4)
            if player.isCompact { ListeningRow(player: player) } else { BoostPanel(player: player) }
        }
        .padding(16)
    }
}

/// The song, and an honest label for the kind of sound that is heard.
private struct SongHeader: View {
    let player: Player
    @State private var isExplaining = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(player.title).font(.system(size: 17, weight: .semibold))
                    .frame(height: 24)
                    .help(player.title)
                Text(player.subtitle).font(.system(size: 13)).foregroundStyle(Color.softInk).frame(height: 20)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if let kind = player.soundKind {
                let isReal = kind.isReal
                Button { isExplaining.toggle() } label: {
                    HStack(spacing: 4) {
                        Text(kind.label).signText()
                        Image(systemName: "info.circle").font(.system(size: 9, weight: .medium))
                    }
                        .foregroundStyle(isReal ? Color.accentEdge : .softInk)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .plate(isReal ? .accentTint.opacity(0.4) : .panel, edge: isReal ? .accentTintEdge : .line, radius: 2)
                }
                .buttonStyle(PressableStyle())
                .fixedSize()
                .help(player.soundExplanation)
                .popover(isPresented: $isExplaining, arrowEdge: .bottom) {
                    Text(player.soundExplanation).font(.system(size: 12)).foregroundStyle(Color.ink)
                        .frame(width: 240, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                        .padding(14)
                }
            }
        }
    }
}

private struct NoticeView: View {
    let notice: Player.Notice
    let apply: (Player.Notice.Remedy) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(notice.text).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let remedy = notice.remedy { TextButton(remedy.rawValue) { apply(remedy) }.fixedSize() }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .plate(notice.isWarning ? .accentTint.opacity(0.4) : .panel, edge: notice.isWarning ? .accentTintEdge : .line, radius: 4)
        .accessibilityElement(children: .contain)
    }
}
