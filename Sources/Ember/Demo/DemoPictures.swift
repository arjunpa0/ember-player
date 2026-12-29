#if DEBUG
import AppKit
import SurroundCore
import SwiftUI

/// Draws the window in each of its states, without a device, sound or the Music app:
/// `swift run Ember --pictures <folder>`. With `--demo` instead, the real window opens on
/// made-up music.
enum DemoPictures {
    enum State: CaseIterable { case ready, closed, surround, someOff, stereoOnly, simulated, boostHeld, warning, receiver, voices, compact, compactStereo, question, files, filesCompact, filesEmpty }

    static func saveIfAsked() -> Bool {
        guard let i = CommandLine.arguments.firstIndex(of: "--pictures"), CommandLine.arguments.count > i + 1 else { return false }
        save(to: URL(filePath: CommandLine.arguments[i + 1]))
        return true
    }

    private static func save(to folder: URL) {
        NSApplication.shared.setActivationPolicy(.prohibited)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let players = State.allCases.map { ($0, Player.demo($0)) }
        // Long enough to notice that a speaker gets no sound.
        RunLoop.main.run(until: .now + 7)
        for (state, player) in players {
            draw(PlayerView(player: player), to: folder.appending(path: "\(state).png"))
            draw(PlayerView(player: player), to: folder.appending(path: "\(state)-dark.png"), isDark: true)
            if state == .surround {
                draw(SoundSettings(player: player, outputs: player.outputs).background(Color.paper), to: folder.appending(path: "settings.png"))
            }
        }
    }

    private static func draw(_ view: some View, to file: URL, isDark: Bool = false) {
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -5_000, y: -5_000), size: host.fittingSize),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: .now + 0.2)
        guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: image)
        try? image.representation(using: .png, properties: [:])?.write(to: file)
    }
}

extension Player {
    static func demo(_ state: DemoPictures.State) -> Player {
        let demo = DemoServices()
        demo.devices.peaks = [.left: 0.2, .right: 0.16, .center: 0.06, .subwoofer: 0.1, .surroundLeft: 0.07, .surroundRight: 0.09,
                              .rearLeft: 0.04, .rearRight: 0.05]
        demo.music.picture = ProcessInfo.processInfo.environment["DEMO_ARTWORK"].flatMap { try? Data(contentsOf: URL(filePath: $0)) }
        switch state {
        case .surround, .voices, .compact, .question, .files, .filesCompact, .filesEmpty: break
        case .ready: demo.music.now.isPlaying = false
        case .closed: demo.music.isAvailable = false; demo.music.canOpen = false
        case .stereoOnly, .compactStereo: demo.music.sendsSurround = false
        case .someOff: demo.devices.peaks[.surroundRight] = 0
        case .simulated: demo.music.sendsSurround = false
        case .boostHeld: demo.devices.boostLimit = 2
        case .warning: demo.music.isSilent = true; demo.music.streamAge = .seconds(60)
        case .receiver: demo.devices.list = [.demoReceiver, .demoLoopback]
        }
        if state == .warning { demo.music.now.track = .init(title: "A Song With a Very Long Title (From the Original Motion Picture)", artist: "Many Singers") }
        let settings = Settings(UserDefaults(suiteName: "demo.\(UUID())")!)
        settings.source = switch state {
        case .question: nil
        case .files, .filesCompact, .filesEmpty: .files
        default: .appleMusic
        }
        let player = Player(demo.all, settings: settings)
        player.isCompact = [.compact, .compactStereo, .filesCompact].contains(state)
        if state == .voices { player.listening = .voices }
        if state == .someOff { player.toggle(.surroundLeft); player.boost = 12 }
        if state == .boostHeld { player.boost = 20 }
        if state == .stereoOnly || state == .compactStereo { player.spreadsStereo = false }
        player.start()
        if state == .files || state == .filesCompact {
            let folder = URL(filePath: "/Songs/Concerts")
            demo.files.folders[folder] = ["Opening Night 5.1", "Rain on the Roof 5.1", "The Long Way Home With a Very Long Title 7.1", "Demo Tape Stereo",
                                          "Damaged Recording", "Harbor Lights 5.1", "Last Train 5.1", "Encore 7.1"].map { folder.appending(path: "\($0).dts") }
            player.open([folder], replacing: true)
        }
        return player
    }
}
#endif
