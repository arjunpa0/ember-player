import Foundation
import SurroundCore
import SurroundEngine
import AppleMusic

/// Everything the player needs from the outside. The app uses the Mac and the Music app
/// (`LiveServices.swift`); the tests use made-up ones.
struct Services {
    let devices: any SoundDevices
    let route: any SurroundRoute
    let music: any MusicApp
    let files: any SoundFiles
}

/// The speakers and headphones connected to the Mac.
protocol SoundDevices {
    func connected() -> [OutputDevice]
    /// Another app than Music plays to the Mac's output.
    var isOtherAppPlaying: Bool { get }
    /// Plays until the result is stopped. `onInterruption`: macOS stopped it, because the device changed.
    func play(_ source: any SoundSource, on output: ResolvedOutput, muted: Set<Speaker>, tracksHead: Bool, boost: Float,
              onInterruption: @escaping @MainActor @Sendable () -> Void) throws -> any Playback
    /// Calls back when a device comes, goes, or the Mac's output changes.
    func watch(_ onChange: @escaping @MainActor @Sendable () -> Void) -> AnyObject
}

/// Sound that is playing on a device.
protocol Playback: AnyObject {
    var isRunning: Bool { get }
    var appliedBoost: Float { get }
    func mute(_ speakers: Set<Speaker>)
    func boost(by factor: Float)
    /// The loudest sample per speaker since the last call.
    func takePeaks() -> [Float]
    /// The speakers that were sent sound since the last call, whether they are on or off.
    func takeSounding() -> Set<Speaker>
    func stop()
}

/// The way real surround gets out of the Music app: by a silent output that has all the speakers.
protocol SurroundRoute: AnyObject {
    var isActive: Bool { get }
    func isLoopback(_ device: OutputDevice) -> Bool
    /// The silent output, set up as 5.1 speakers. `nil` if it isn't installed.
    func prepare() -> OutputDevice?
    /// Makes it the Mac's output. Returns whether that worked.
    func begin() -> Bool
    /// Gives the Mac its own output back.
    func end()
    /// The Mac's real output, also while the silent one stands in for it.
    func macOutputID() -> String?
    /// Passes the volume keys on to the device that is heard.
    func passOnVolume(to deviceID: String)
}

/// The listener's own sound files.
protocol SoundFiles {
    /// These files, and the sound files in these folders.
    func soundFiles(in urls: [URL]) async -> [URL]
    /// What a list says about a file. Throws like `open`.
    func details(of url: URL) async throws -> SoundFileDetails
    /// Throws an error that says in words what is wrong with the file.
    func open(_ url: URL) async throws -> SoundFile
}

struct SoundFileDetails {
    let title: String
    let artist: String?
    /// The speakers it was made for, such as "5.1".
    let channels: String
    /// In seconds.
    let duration: Double
}

/// A sound file that is ready to be played.
struct SoundFile {
    let title: String
    let artist: String?
    let artwork: Data?
    /// The kind of file, such as "Dolby Digital".
    let format: String
    /// The speakers it was made for, such as "5.1".
    let channels: String
    let sound: any SeekableSound
}

/// Sound that can be played from any place.
nonisolated protocol SeekableSound: SoundSource {
    var position: Int { get }
    var frameCount: Int { get }
    var isFinished: Bool { get }
    /// Not all of it could be decoded.
    var hasFailed: Bool { get }
    func seek(to frame: Int)
}

/// The Music app.
protocol MusicApp {
    /// It is open and can be listened to.
    var isAvailable: Bool { get }
    /// It has an output open now. It may still be playing silence.
    var isUsingSound: Bool { get }
    var forcesHeadphoneMix: Bool { get }
    func listen(from loopback: OutputDevice?, clockDeviceID: String?) async throws -> any MusicStream
    func status() async -> MusicStatus
    func artwork() async -> Data?
    func send(_ command: MusicCommand) async
    /// Opens it if needed. `inFront`: also brings it before other windows.
    func open(inFront: Bool) async
    /// Calls back when any app starts or stops being able to make sound.
    func watchAvailability(_ onChange: @escaping @MainActor @Sendable () -> Void) -> AnyObject
    func watchTrack(_ onChange: @escaping @MainActor @Sendable (MusicTrack?) -> Void) -> AnyObject
}

/// The sound of the Music app, arriving live. Until it is stopped, Music isn't heard by itself.
protocol MusicStream: AnyObject {
    var buffer: LiveBuffer { get }
    /// It can carry more than left and right.
    var isSurround: Bool { get }
    /// Music moved to another sample rate, so this no longer fits.
    var isOutdated: Bool { get }
    var age: Duration { get }
    func stop()
}
