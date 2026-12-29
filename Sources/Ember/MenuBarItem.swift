import AppKit
import MacAudio
import SwiftUI
import UniformTypeIdentifiers

/// Ember's icon in the menu bar. A click opens the player below it, a right click a short menu, and
/// files that are dropped on it are played.
final class MenuBarItem: NSObject {
    private let player: Player
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var shownKind: Player.SoundKind?

    init(player: Player) {
        self.player = player
        super.init()

        let content = NSHostingController(rootView: PlayerView(player: player, chooseFiles: { [weak self] in self?.chooseFiles() })
            // Larger than the player, so it also colors the arrow.
            .background { Color.panel.scaleEffect(1.5) })
        content.sizingOptions = .preferredContentSize
        popover.contentViewController = content
        popover.behavior = .transient

        followSoundKind()
        item.button?.window?.registerForDraggedTypes([.fileURL])
        item.button?.window?.delegate = self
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

    /// Asks for files or folders, and plays them.
    @objc func chooseFiles() {
        popover.performClose(nil)
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        // DTS and some others have no type of their own in macOS.
        panel.allowedContentTypes = [.audio, .mpeg4Movie] + AudioFileDecoder.fileEndings.union(["dts"]).compactMap { UTType(filenameExtension: $0) }
        panel.message = "Choose sound files, or folders with sound files."
        panel.prompt = "Play"
        guard panel.runModal() == .OK else { return }
        player.open(panel.urls)
        open()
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
        menu.addItem(entry(player.isPlaying ? "Pause" : "Play", #selector(playOrPause)))
        menu.addItem(entry("Next Song", #selector(nextSong)))
        menu.addItem(.separator())
        menu.addItem(entry("Open Files…", #selector(chooseFiles)))
        if player.files.current != nil { menu.addItem(entry("Back to Apple Music", #selector(closeFile))) }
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
    @objc private func nextSong() { player.goToNext() }
    @objc private func closeFile() { player.closeFile() }
    @objc private func showMusicApp() { player.showMusicApp() }
}

extension MenuBarItem: NSWindowDelegate, NSDraggingDestination {
    func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { files(in: sender).isEmpty ? [] : .copy }

    func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let files = files(in: sender)
        guard !files.isEmpty else { return false }
        player.open(files)
        open()
        return true
    }

    private func files(in drag: any NSDraggingInfo) -> [URL] {
        drag.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }
}
