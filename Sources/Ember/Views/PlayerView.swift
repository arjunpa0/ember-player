import SwiftUI

/// The whole window: the record among its speakers, then the song and the controls.
struct PlayerView: View {
    let player: Player
    static let width: CGFloat = 420

    var body: some View {
        VStack(spacing: 0) {
            SpeakerRing(player: player)
            Rectangle().fill(Color.line).frame(height: 1)
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    SongHeader(player: player)
                    SeekBar(position: player.music.progress?.position ?? 0, duration: player.music.progress?.duration,
                            seek: player.music.seek)
                }
                if let notice = player.notice { NoticeView(notice: notice, apply: player.apply) }
                HStack {
                    TransportButtons(player: player)
                    Spacer(minLength: 16)
                    OutputButton(player: player)
                }
                .padding(.top, 4)
                BoostPanel(player: player)
            }
            .padding(16)
        }
        .frame(width: Self.width)
        .background(Color.paper)
        .foregroundStyle(Color.ink)
        .tint(.accent)
    }
}

/// The song, and an honest label for the kind of sound that is heard.
private struct SongHeader: View {
    let player: Player
    @State private var isExplaining = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(player.title).font(.compact(18)).tracking(-0.18)
                    .frame(height: 24)
                    .help(player.title)
                Text(player.subtitle).font(.compact(14, medium: false)).foregroundStyle(Color.softInk).frame(height: 20)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if let kind = player.soundKind {
                let isReal = kind == .realSurround
                Button { isExplaining.toggle() } label: {
                    Text(kind.label).signText()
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
