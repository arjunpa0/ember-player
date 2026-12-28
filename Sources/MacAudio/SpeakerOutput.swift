import AVFAudio
import SurroundCore
import SurroundEngine

public enum OutputError: LocalizedError {
    case disconnected(String)
    case unsupported(String)

    public var errorDescription: String? {
        switch self {
        case .disconnected(let name): "\(name) isn't connected any more."
        case .unsupported(let name): "\(name) can't play right now."
        }
    }
}

/// Plays one source on one device. To change either, stop it and make another; the source
/// keeps going.
@MainActor
public final class SpeakerOutput {
    private let engine = AVAudioEngine()
    private let mixer: Mixer
    private var observer: (any NSObjectProtocol)?

    /// `onInterruption` is called when macOS stops playback because the device changed,
    /// for example when it switches sample rate. `tracksHead` only matters for 3D sound: the
    /// speakers then stay in place in the room when the listener's head turns.
    public init(playing source: any SoundSource, on output: ResolvedOutput, muted: Set<Speaker> = [],
                tracksHead: Bool = false, boost: Float = 1, onInterruption: @escaping @MainActor @Sendable () -> Void) throws {
        guard let id = DeviceList.objectID(of: output.device.id) else { throw OutputError.disconnected(output.device.name) }
        mixer = Mixer(source: source, output: output.mode.mixLayout, muted: muted, boost: boost)
        try engine.outputNode.auAudioUnit.setDeviceID(id)
        let hardware = engine.outputNode.outputFormat(forBus: 0)
        guard hardware.sampleRate > 0, hardware.channelCount > 0 else { throw OutputError.unsupported(output.device.name) }
        try AudioGraph.connect(engine, mixer, output, deviceChannels: Int(hardware.channelCount), deviceRate: hardware.sampleRate,
                               tracksHead: tracksHead)
        engine.prepare()
        try engine.start()
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { _ in MainActor.assumeIsolated { onInterruption() } }
    }

    public var isRunning: Bool { engine.isRunning }
    public func mute(_ speakers: Set<Speaker>) { mixer.mute(speakers) }
    public func boost(by factor: Float) { mixer.boost(by: factor) }
    public var appliedBoost: Float { mixer.appliedBoost }
    public func takePeaks() -> [Float] { mixer.takePeaks() }
    public func takeSounding() -> Set<Speaker> { mixer.takeSounding() }

    /// Fades out and stops. Blocks for the few milliseconds of the fade.
    public func stop() {
        observer.map(NotificationCenter.default.removeObserver)
        observer = nil
        mixer.close()
        for _ in 0..<40 where engine.isRunning && !mixer.isSilent { usleep(1_000) }
        engine.stop()
    }
}
