import SwiftUI

@main
enum Main {
    static func main() {
        #if DEBUG
        if DemoPictures.saveIfAsked() { return }
        #endif
        EmberApp.main()
    }
}

struct EmberApp: App {
    @State private var player: Player

    init() {
        #if DEBUG
        if CommandLine.arguments.contains("--demo") {
            player = .demo(.someOff)
            return
        }
        #endif
        player = Player(.live())
        player.start()
    }

    var body: some Scene {
        Window("Ember", id: "player") {
            PlayerView(player: player)
                .modifier(FillsTitleBar())
                .onAppear { NSApp.appearance = NSAppearance(named: .aqua) }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in player.stop() }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            CommandMenu("Playback") {
                Button(player.isMusicPlaying ? "Pause" : "Play") { player.playOrPause() }.keyboardShortcut(.space, modifiers: [])
                Button("Next Song") { Task { await player.music.send(.nextTrack) } }.keyboardShortcut(.rightArrow)
                Button("Previous Song") { Task { await player.music.send(.previousTrack) } }.keyboardShortcut(.leftArrow)
                Divider()
                Button("Forward 10 Seconds") { player.music.skip(by: 10) }.keyboardShortcut(.rightArrow, modifiers: [])
                Button("Back 10 Seconds") { player.music.skip(by: -10) }.keyboardShortcut(.leftArrow, modifiers: [])
                Divider()
                Button("Show Music App") { player.showMusicApp() }.keyboardShortcut("m", modifiers: [.command, .shift])
            }
        }
    }
}

/// The design runs up to the top edge, behind the window's buttons. (Ignoring the safe area would
/// do that too, but leaves the window too tall by the height of its title bar.)
private struct FillsTitleBar: ViewModifier {
    /// Asked once. Measuring it in the window would change the layout that is being measured.
    private static let titleBarHeight = NSWindow.frameRect(forContentRect: .zero, styleMask: .titled).height

    func body(content: Content) -> some View { content.padding(.top, -Self.titleBarHeight) }
}
