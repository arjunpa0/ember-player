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

/// Ember lives in the menu bar, without a window or a place in the Dock. See `MenuBarItem`.
struct EmberApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        // An app needs a scene, and the shortcuts below need one to belong to. This one never opens.
        SwiftUI.Settings { EmptyView() }
            .commands {
                CommandGroup(replacing: .appSettings) {}
                PlaybackCommands(player: delegate.player, chooseFiles: delegate.chooseFiles)
            }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let player: Player
    private let isDemo: Bool
    private var menuBarItem: MenuBarItem?

    override init() {
        #if DEBUG
        isDemo = CommandLine.arguments.contains("--demo")
        player = isDemo ? .demo(.someOff) : Player(.live())
        #else
        isDemo = false
        player = Player(.live())
        #endif
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The finished app says so in its Info.plist too; this is for `swift run`.
        NSApp.setActivationPolicy(.accessory)
        if !isDemo { player.start() }
        let item = MenuBarItem(player: player)
        menuBarItem = item
        // Shows where Ember is. The icon needs a moment to find its place in the menu bar.
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            item.open()
        }
    }

    /// Opened again, from the Applications folder for example.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        menuBarItem?.open()
        return false
    }

    /// Files that were opened with Ember in the Finder, or dropped on it.
    func application(_ application: NSApplication, open urls: [URL]) { player.open(urls.filter(\.isFileURL)) }

    func chooseFiles(_ purpose: FilePurpose) { menuBarItem?.chooseFiles(purpose) }

    func applicationWillTerminate(_ notification: Notification) { player.stop() }
}

/// The keyboard shortcuts, while the player is open.
private struct PlaybackCommands: Commands {
    let player: Player
    let chooseFiles: ChooseFiles

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Open Folder…") { chooseFiles(.replacing) }.keyboardShortcut("o")
            Button("Add Songs…") { chooseFiles(.adding) }.keyboardShortcut("o", modifiers: [.command, .shift])
        }
        CommandMenu("Playback") {
            Button(player.isPlaying ? "Pause" : "Play") { player.playOrPause() }.keyboardShortcut(.space, modifiers: [])
            Button("Next Song") { player.goToNext() }.keyboardShortcut(.rightArrow)
            Button("Previous Song") { player.goToPrevious() }.keyboardShortcut(.leftArrow)
            Divider()
            Button("Forward 10 Seconds") { player.skip(by: 10) }.keyboardShortcut(.rightArrow, modifiers: [])
            Button("Back 10 Seconds") { player.skip(by: -10) }.keyboardShortcut(.leftArrow, modifiers: [])
            Divider()
            Button("Show Music App") { player.showMusicApp() }.keyboardShortcut("m", modifiers: [.command, .shift])
        }
    }
}
