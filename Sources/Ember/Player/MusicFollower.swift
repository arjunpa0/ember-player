import AppKit
import AppleMusic
import Observation
import SurroundCore

/// Follows what the Music app plays, and controls it.
@Observable
final class MusicFollower {
    private(set) var track: MusicTrack? { didSet { if track != oldValue { trackChanged() } } }
    /// `nil` if there is nothing to seek in.
    private(set) var progress: MusicProgress?
    private(set) var artwork: NSImage?
    /// `nil` when Music didn't say.
    private(set) var isPlaying: Bool?
    /// The listener didn't allow this app to control Music.
    private(set) var isDenied = false

    @ObservationIgnored var onNewTrack: () -> Void = {}
    /// Something may have changed. Called at least twice a second.
    @ObservationIgnored var onUpdate: () -> Void = {}

    private let music: any MusicApp
    private var announcements: AnyObject?
    private var following: Task<Void, Never>?
    private var loadingArtwork: Task<Void, Never>?
    /// Goes up with every command, so that an answer from before it can be told apart.
    private var commands = 0

    init(_ music: any MusicApp) {
        self.music = music
        announcements = music.watchTrack { [weak self] track in
            guard let self else { return }
            self.track = track
            // Music also announces play and pause. Don't wait for the next regular look.
            if following != nil { Task { await self.update() } }
        }
    }

    /// Starts asking Music where it is, twice a second. macOS asks for permission the first time.
    func start() {
        guard following == nil else { return }
        loadArtwork()
        following = Task { [weak self] in
            while !Task.isCancelled {
                await self?.update()
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    /// Leaves Music alone until the next `start`.
    func stop() {
        following?.cancel()
        following = nil
    }

    func update() async {
        let before = commands
        let status = await music.status()
        guard !Task.isCancelled else { return }
        // An answer from before or during a command would make the screen jump back.
        guard before == commands else { return }
        isDenied = !status.isAllowed
        isPlaying = status.isPlaying
        progress = status.progress
        if let track = status.track { self.track = track }
        onUpdate()
    }

    func seek(to seconds: Double) {
        guard let duration = progress?.duration else { return }
        let place = min(max(0, seconds), max(0, duration - 1))
        progress?.position = place
        Task { await send(.seek(to: place)) }
    }

    func skip(by seconds: Double) { seek(to: (progress?.position ?? 0) + seconds) }

    func send(_ command: MusicCommand) async {
        switch command {
        case .play: isPlaying = isPlaying.map { _ in true }
        case .pause: isPlaying = isPlaying.map { _ in false }
        case .nextTrack, .previousTrack, .seek: break
        }
        commands += 1
        await music.send(command)
        commands += 1
        onUpdate()
    }

    private func trackChanged() {
        onNewTrack()
        // Not before `start`, because this needs the permission too.
        if following != nil { loadArtwork() }
    }

    private func loadArtwork() {
        loadingArtwork?.cancel()
        guard track != nil else { return artwork = nil }
        loadingArtwork = Task {
            // The old picture stays until the new one is there, so nothing flashes.
            let data = await music.artwork()
            guard !Task.isCancelled else { return }
            artwork = data.flatMap(NSImage.init(data:))
        }
    }
}
