import AppKit
import AppleMusic
import MacAudio
import SurroundCore
import SurroundEngine

extension Services {
    static func live() -> Services {
        Services(devices: MacSoundDevices(), route: SilentOutputRoute(), music: AppleMusicApp(), files: MacSoundFiles())
    }
}

extension SpeakerOutput: Playback {}
extension AppCapture: MusicStream {}
extension SilentOutputRoute: SurroundRoute {}
extension RecordedSound: SeekableSound {}

private struct MacSoundDevices: SoundDevices {
    func connected() -> [OutputDevice] { DeviceList.connected() }

    var isOtherAppPlaying: Bool {
        AudioApp.isAnyPlaying(except: [MusicRemote.bundleID, Bundle.main.bundleIdentifier ?? ""])
    }

    func play(_ source: any SoundSource, on output: ResolvedOutput, muted: Set<Speaker>, tracksHead: Bool, boost: Float,
              onInterruption: @escaping @MainActor @Sendable () -> Void) throws -> any Playback {
        try SpeakerOutput(playing: source, on: output, muted: muted, tracksHead: tracksHead, boost: boost,
                          onInterruption: onInterruption)
    }

    func watch(_ onChange: @escaping @MainActor @Sendable () -> Void) -> AnyObject { DeviceList.watcher(onChange: onChange) }
}

private struct MacSoundFiles: SoundFiles {
    func soundFiles(in urls: [URL]) async -> [URL] { await Self.find(in: urls) }
    func details(of url: URL) async throws -> SoundFileDetails { try await Self.look(at: url) }
    func open(_ url: URL) async throws -> SoundFile { try await Self.read(url) }

    @concurrent private static func find(in urls: [URL]) async -> [URL] {
        urls.flatMap { url -> [URL] in
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { return [url] }
            let inside = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .skipsPackageDescendants])
            return (inside?.allObjects as? [URL] ?? [])
                .filter { SoundFileReader.endings.contains($0.pathExtension.lowercased()) }
                // As in the Finder, so that song 2 comes before song 10.
                .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        }
    }

    @concurrent private static func look(at url: URL) async throws -> SoundFileDetails {
        let decoder = try SoundFileReader.open(url), info = decoder.info
        return SoundFileDetails(title: info.title ?? url.deletingPathExtension().lastPathComponent, artist: info.artist,
                                channels: info.channels, duration: Double(decoder.frameCount) / decoder.sampleRate)
    }

    /// In the background, because the file may be long, or on a slow disk.
    @concurrent private static func read(_ url: URL) async throws -> SoundFile {
        let decoder = try SoundFileReader.open(url), info = decoder.info
        return SoundFile(title: info.title ?? url.deletingPathExtension().lastPathComponent, artist: info.artist, artwork: info.artwork,
                         format: info.format, channels: info.channels, sound: RecordedSound(decoder))
    }
}

private struct AppleMusicApp: MusicApp {
    private nonisolated static let app = AudioApp(name: "Music", bundleID: MusicRemote.bundleID)

    var isAvailable: Bool { Self.app.isAvailable }
    var isUsingSound: Bool { Self.app.isUsingSound }
    var forcesHeadphoneMix: Bool { MusicSettings.forcesHeadphoneMix }

    func listen(from loopback: OutputDevice?, clockDeviceID: String?) async throws -> any MusicStream {
        try await Self.capture(from: loopback, clockDeviceID: clockDeviceID)
    }

    /// In the background, because macOS holds this up while it asks for permission.
    @concurrent private static func capture(from loopback: OutputDevice?, clockDeviceID: String?) async throws -> AppCapture {
        try AppCapture(app, from: loopback, clockDeviceID: clockDeviceID)
    }

    func status() async -> MusicStatus { await MusicRemote.status() }
    func artwork() async -> Data? { await MusicRemote.artwork() }
    func send(_ command: MusicCommand) async { await MusicRemote.send(command) }

    func open(inFront: Bool) async {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: MusicRemote.bundleID) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = inFront
        _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    func watchAvailability(_ onChange: @escaping @MainActor @Sendable () -> Void) -> AnyObject { AudioApp.watcher(onChange: onChange) }
    func watchTrack(_ onChange: @escaping @MainActor @Sendable (MusicTrack?) -> Void) -> AnyObject { MusicTrackObserver(onChange: onChange) }
}
