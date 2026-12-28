import AppKit
import SwiftUI

/// Ember's icon in the menu bar. A click opens the player below it, a right click a short menu.
final class MenuBarItem: NSObject {
    private let player: Player
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var shownKind: Player.SoundKind?

    init(player: Player) {
        self.player = player
        super.init()

        let content = NSHostingController(rootView: PlayerView(player: player)
            // Larger than the player, so it also colors the arrow.
            .background { Color.panel.scaleEffect(1.5) })
        content.sizingOptions = .preferredContentSize
        popover.contentViewController = content
        popover.behavior = .transient

        followSoundKind()
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    /// Keeps the tag beside the icon up to date.
    private func followSoundKind() {
        let kind = withObservationTracking { player.soundKind } onChange: { [weak self] in
            // Called just before the change, so look again right after it.
            Task { @MainActor in self?.followSoundKind() }
        }
        guard item.button?.image == nil || kind != shownKind else { return }
        shownKind = kind
        item.button?.image = MenuBarIcon.image(for: kind)
        item.button?.toolTip = kind.map { "Ember: \($0.label)" } ?? "Ember"
    }

    func open() {
        guard let button = item.button, !popover.isShown else { return }
        NSApp.activate()
        // The menu bar can be dark while the Mac is light. The player follows the Mac.
        popover.appearance = NSApp.effectiveAppearance
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        let window = popover.contentViewController?.view.window
        window?.makeKey()
        // Or the first slider would look chosen before anything was.
        window?.makeFirstResponder(nil)
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            popover.performClose(nil)
            showMenu()
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            open()
        }
    }

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(entry(player.isMusicPlaying ? "Pause" : "Play", #selector(playOrPause)))
        menu.addItem(entry("Next Song", #selector(nextSong)))
        menu.addItem(entry("Show Music App", #selector(showMusicApp)))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Ember", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
        // Only for this click. A menu that stays would open on every click, instead of the player.
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    private func entry(_ title: String, _ action: Selector) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        entry.target = self
        return entry
    }

    @objc private func playOrPause() { player.playOrPause() }
    @objc private func nextSong() { Task { await player.music.send(.nextTrack) } }
    @objc private func showMusicApp() { player.showMusicApp() }
}
