#if DEBUG
import AppKit
import AppleMusic
import SurroundCore
import SurroundEngine

/// A made-up Mac and Music app, for the tests and for pictures of the window. Nothing here makes
/// a sound or touches a real device.
final class DemoServices {
    let devices = DemoDevices()
    let route = DemoRoute()
    let music = DemoMusic()
    /// Everything that happened, in order.
    private(set) var log: [String] = []

    init() {
        let note: (String) -> Void = { [weak self] in self?.log.append($0) }
        devices.note = note
        route.note = note
        music.note = note
    }

    var all: Services { Services(devices: devices, route: route, music: music) }
}

extension OutputDevice {
    static let demoHeadphones = OutputDevice(id: "pods", name: "AirPods Pro", isHeadphones: true, channelCount: 2)
    static let demoMac = OutputDevice(id: "BuiltInSpeakerDevice", name: "MacBook Pro Speakers", isHeadphones: false, channelCount: 2)
    static let demoReceiver = OutputDevice(
        id: "receiver", name: "Living Room Receiver", isHeadphones: false, channelCount: 8,
        speakerChannels: Dictionary(uniqueKeysWithValues: SpeakerLayout.surround71.speakers.enumerated().map { ($1, $0) }))
    static let demoLoopback = OutputDevice(id: "loopback", name: "Ember", isHeadphones: false, channelCount: 16)
}

final class DemoDevices: SoundDevices {
    var list: [OutputDevice] = [.demoHeadphones, .demoMac, .demoLoopback]
    var isOtherAppPlaying = false
    var peaks: [Speaker: Float] = [:]
    /// The most Boost this output allows, as a factor.
    var boostLimit: Float = 100
    var note: (String) -> Void = { _ in }
    private(set) var playback: DemoPlayback?
    private var onChange: () -> Void = {}


    func connected() -> [OutputDevice] { list }

    func play(_ source: any SoundSource, on output: ResolvedOutput, muted: Set<Speaker>, tracksHead: Bool, boost: Float,
              onInterruption: @escaping @MainActor @Sendable () -> Void) throws -> any Playback {
        note("play on \(output.device.name)")
        let playback = DemoPlayback(output.mode.mixLayout.speakers, peaks: peaks, muted: muted, boost: boost, limit: boostLimit)
        self.playback = playback
        return playback
    }

    func watch(_ onChange: @escaping @MainActor @Sendable () -> Void) -> AnyObject {
        self.onChange = onChange
        return self
    }

    func connect(_ devices: [OutputDevice]) {
        list = devices
        onChange()
    }
}

final class DemoPlayback: Playback {
    private(set) var isRunning = true
    private(set) var muted: Set<Speaker>
    private(set) var appliedBoost: Float
    private let speakers: [Speaker]
    private let peaks: [Speaker: Float]
    private let limit: Float

    init(_ speakers: [Speaker], peaks: [Speaker: Float], muted: Set<Speaker>, boost: Float, limit: Float) {
        self.speakers = speakers
        self.peaks = peaks
        self.muted = muted
        self.limit = limit
        appliedBoost = min(boost, limit)
    }

    func mute(_ speakers: Set<Speaker>) { muted = speakers }
    func boost(by factor: Float) { appliedBoost = min(factor, limit) }
    func takePeaks() -> [Float] {
        speakers.enumerated().map { i, speaker in
            muted.contains(speaker) ? 0 : (peaks[speaker] ?? 0) * (Self.pulses ? pulse(i) : 1)
        }
    }

    /// The live demo has a beat, a little different for each speaker. Pictures and tests stand still.
    private static let pulses = CommandLine.arguments.contains("--demo")
    private func pulse(_ i: Int) -> Float {
        let beat = (Date.timeIntervalSinceReferenceDate * 2 + Double(i) * 0.3).truncatingRemainder(dividingBy: 1)
        return Float(2 * exp(-beat * 4))
    }

    func takeSounding() -> Set<Speaker> { Set(peaks.filter { $0.value > 0 }.keys) }
    func stop() { isRunning = false }
}

final class DemoRoute: SurroundRoute {
    var canBegin = true
    var macOutput: String? = OutputDevice.demoHeadphones.id
    var note: (String) -> Void = { _ in }
    private(set) var isActive = false

    func isLoopback(_ device: OutputDevice) -> Bool { device == .demoLoopback }
    func prepare() -> OutputDevice? { .demoLoopback }
    func begin() -> Bool {
        isActive = canBegin
        note("borrow the Mac's output")
        return canBegin
    }
    func end() {
        if isActive { note("give the Mac's output back") }
        isActive = false
    }
    func macOutputID() -> String? { macOutput }
    func passOnVolume(to deviceID: String) {}
}

final class DemoMusic: MusicApp {
    var isAvailable = true
    var canOpen = true
    var isUsingSound: Bool { isAvailable && now.isPlaying == true }
    var forcesHeadphoneMix = false
    var now = MusicStatus(isPlaying: true, track: MusicTrack(title: "Midnight City", artist: "M83"),
                          progress: MusicProgress(position: 102, duration: 243))
    var picture: Data?
    var sendsSurround = true
    var isSilent = false
    var streamAge = Duration.zero
    var note: (String) -> Void = { _ in }
    private(set) var stream: DemoStream?
    private var onAvailability: () -> Void = {}

    func listen(from loopback: OutputDevice?, clockDeviceID: String?) async throws -> any MusicStream {
        note(loopback == nil ? "listen in stereo" : "listen in 5.1")
        let stream = DemoStream(isSurround: loopback != nil, playsSurround: sendsSurround, isSilent: isSilent, age: streamAge) { [note] in
            note("stop listening")
        }
        self.stream = stream
        return stream
    }

    func status() async -> MusicStatus { isAvailable ? now : MusicStatus() }
    func artwork() async -> Data? { picture }

    func send(_ command: MusicCommand) async {
        note("\(command)")
        if command == .play { now.isPlaying = true }
        if command == .pause { now.isPlaying = false }
        if case .seek(let place) = command { now.progress?.position = place }
    }

    func open(inFront: Bool) async {
        note("open Music")
        if canOpen { openOrQuit(isAvailable: true) }
    }

    func watchAvailability(_ onChange: @escaping @MainActor @Sendable () -> Void) -> AnyObject {
        onAvailability = onChange
        return self
    }

    func watchTrack(_ onChange: @escaping @MainActor @Sendable (MusicTrack?) -> Void) -> AnyObject { self }

    func openOrQuit(isAvailable: Bool) {
        self.isAvailable = isAvailable
        onAvailability()
    }
}

final class DemoStream: MusicStream {
    let buffer: LiveBuffer
    let isSurround: Bool
    let isOutdated = false
    let age: Duration
    private let onStop: () -> Void

    init(isSurround: Bool, playsSurround: Bool, isSilent: Bool, age: Duration, onStop: @escaping () -> Void) {
        self.isSurround = isSurround
        self.age = age
        self.onStop = onStop
        let layout = isSurround ? SpeakerLayout.surround51 : .stereo
        buffer = LiveBuffer(layout: layout, sampleRate: 48_000)
        let frame = (0..<layout.channelCount).map { Float(isSilent || ($0 > 1 && !playsSurround) ? 0 : 0.1) }
        buffer.write(frame, stride: frame.count, offsets: Array(frame.indices), count: 1)
    }

    func stop() { onStop() }
}
#endif
