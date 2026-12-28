import AppKit
import AppleMusic
import MacAudio
import SurroundCore
import SurroundEngine

extension Services {
    static func live() -> Services {
        Services(devices: MacSoundDevices(), route: SilentOutputRoute(), music: AppleMusicApp())
    }
}

extension SpeakerOutput: Playback {}
extension AppCapture: MusicStream {}
extension SilentOutputRoute: SurroundRoute {}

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
