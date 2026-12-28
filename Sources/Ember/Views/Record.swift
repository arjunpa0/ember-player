import SwiftUI

/// The song's picture on a record. Click it to see the Music app.
struct Record: View {
    let artwork: NSImage?
    let showMusicApp: () -> Void

    var body: some View {
        Button(action: showMusicApp) {
            ZStack {
                Circle().fill(Color.vinyl)
                ForEach([(8.0, 0.15), (16, 0.1), (24, 0.15)], id: \.0) { inset, opacity in
                    Circle().inset(by: inset).strokeBorder(Color.white.opacity(opacity))
                }
                Circle().fill(Color.accent)
                    .overlay { if let artwork { Image(nsImage: artwork).resizable().scaledToFill() } }
                    .clipShape(.circle)
                    .frame(width: 108, height: 108)
                Circle().fill(Color.hub).stroke(Color.vinyl).frame(width: 20, height: 20)
                Circle().fill(Color.vinyl).frame(width: 6, height: 6)
            }
            .frame(width: 184, height: 184)
            .contentShape(.circle)
        }
        .buttonStyle(PressableStyle())
        .help("Show the Music app")
        .accessibilityLabel("Show the Music app")
    }
}
