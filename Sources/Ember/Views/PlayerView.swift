import SwiftUI

/// The whole player: the record among its speakers, then the song and the controls. The compact one
/// leaves out the record and Boost.
struct PlayerView: View {
    let player: Player
    var chooseFiles: () -> Void = {}
    static let width: CGFloat = 420

    var body: some View {
        content
            .frame(width: Self.width)
            .background(Color.paper)
            .foregroundStyle(Color.ink)
            .tint(.accent)
    }

    private var content: some View {
        VStack(spacing: 0) {
            if !player.isCompact {
                SpeakerRing(player: player)
                Rectangle().fill(Color.line).frame(height: 1)
            }
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    SongHeader(player: player)
                    SeekBar(position: player.progress?.position ?? 0, duration: player.progress?.duration, seek: player.seek)
                }
                if let notice = player.notice { NoticeView(notice: notice, apply: player.apply) }
                HStack {
                    TransportButtons(player: player)
                    FileButton(player: player, chooseFiles: chooseFiles)
                    Spacer(minLength: 16)
                    OutputButton(player: player)
                }
                .padding(.top, 4)
                if player.isCompact {
                    HStack {
                        ListeningRow(player: player)
                        Spacer(minLength: 8)
                        SizeButton(player: player)
                    }
                } else {
                    BoostPanel(player: player)
                }
            }
            .padding(16)
        }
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
