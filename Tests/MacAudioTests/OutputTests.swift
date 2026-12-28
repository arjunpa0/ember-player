import AVFAudio
import SurroundCore
import SurroundEngine
@testable import MacAudio
import Testing

/// Plays a speaker test through the real audio graph, offline, and returns each device
/// channel's loudness (RMS).
func deviceLevels(_ speaker: Speaker, on device: OutputDevice, rate: Double = 48_000) throws -> [Float] {
    var prefs = OutputPreferences()
    prefs.deviceID = device.id
    let output = try #require(prefs.resolve(connected: [device], macOutputID: nil))
    let engine = AVAudioEngine()
    let format = device.channelCount > 2
        ? AVAudioFormat(standardFormatWithSampleRate: rate, channelLayout: AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | UInt32(device.channelCount))!)
        : AVAudioFormat(standardFormatWithSampleRate: rate, channels: AVAudioChannelCount(device.channelCount))!
    try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 1_024)
    let mixer = Mixer(source: SpeakerTest([speaker], layout: output.mode.mixLayout, sampleRate: 44_100), output: output.mode.mixLayout)
    try AudioGraph.connect(engine, mixer, output, deviceChannels: device.channelCount, deviceRate: rate)
    try engine.start()
    defer { engine.stop() }
    let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 1_024)!
    var sums = [Float](repeating: 0, count: device.channelCount), frames = 0
    while frames < Int(rate * 0.8) {
        try #require(try engine.renderOffline(1_024, to: buffer) == .success)
        for c in sums.indices { for i in 0..<Int(buffer.frameLength) { let v = buffer.floatChannelData![c][i]; sums[c] += v * v } }
        frames += Int(buffer.frameLength)
    }
    return sums.map { ($0 / Float(frames)).squareRoot() }
}

@Suite(.serialized) struct GraphTests {
    let wired: [Speaker: Int] = [.left: 0, .right: 1, .center: 2, .subwoofer: 3, .surroundLeft: 4, .surroundRight: 5]

    @Test(arguments: SpeakerLayout.surround51.speakers, [6, 16])
    func `each speaker's sound reaches only its own channel`(speaker: Speaker, channels: Int) throws {
        let d = OutputDevice(id: "d", name: "d", isHeadphones: false, channelCount: channels, speakerChannels: wired)
        let levels = try deviceLevels(speaker, on: d)
        #expect(levels.indices.filter { levels[$0] > 0.0001 } == [wired[speaker]!], "\(levels)")
    }

    @Test func `unusual wiring is respected`() throws {
        let d = OutputDevice(id: "d", name: "d", isHeadphones: false, channelCount: 8,
                             speakerChannels: [.left: 6, .right: 7, .center: 1, .surroundLeft: 3, .surroundRight: 4])
        let levels = try deviceLevels(.surroundLeft, on: d)
        #expect(levels.indices.filter { levels[$0] > 0.0001 } == [3], "\(levels)")
    }

    @Test func `stereo speakers keep left and right apart`() throws {
        let d = OutputDevice(id: "d", name: "d", isHeadphones: false, channelCount: 2)
        let left = try deviceLevels(.left, on: d), right = try deviceLevels(.right, on: d)
        #expect(left[0] > 0.01 && left[1] == 0 && right[1] > 0.01 && right[0] == 0)
    }

    @Test func `two speakers play every speaker of the room on its side`() throws {
        let d = OutputDevice(id: "d", name: "d", isHeadphones: false, channelCount: 2)
        let l = try deviceLevels(.surroundLeft, on: d), r = try deviceLevels(.surroundRight, on: d), c = try deviceLevels(.center, on: d)
        #expect(l[0] > 0.01 && l[1] == 0 && r[1] > 0.01 && r[0] == 0 && c[0] > 0.01 && c[0] == c[1])
    }

    @Test func `3D for headphones puts every speaker on its side`() throws {
        let d = OutputDevice(id: "d", name: "d", isHeadphones: true, channelCount: 2)
        for speaker in [Speaker.left, .surroundLeft] { let l = try deviceLevels(speaker, on: d); #expect(l[0] > l[1] * 1.3, "\(speaker) \(l)") }
        for speaker in [Speaker.right, .surroundRight] { let l = try deviceLevels(speaker, on: d); #expect(l[1] > l[0] * 1.3, "\(speaker) \(l)") }
        let c = try deviceLevels(.center, on: d)
        #expect(c[0] > 0.001 && abs(c[0] - c[1]) < c[0] * 0.15, "\(c)")
        #expect(try deviceLevels(.subwoofer, on: d)[0] > 0.001)
    }

    @Test(arguments: [true, false]) func `head tracking is only on when asked for`(isOn: Bool) throws {
        let d = OutputDevice(id: "d", name: "d", isHeadphones: true, channelCount: 2)
        let output = try #require(OutputPreferences().resolve(connected: [d], macOutputID: nil))
        let engine = AVAudioEngine()
        let mixer = Mixer(source: SpeakerTest([.left], layout: .surround51, sampleRate: 48_000), output: .surround51)
        try engine.enableManualRenderingMode(.offline, format: AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!, maximumFrameCount: 512)
        try AudioGraph.connect(engine, mixer, output, deviceChannels: 2, deviceRate: 48_000, tracksHead: isOn)
        let room = try #require(engine.attachedNodes.compactMap { $0 as? AVAudioEnvironmentNode }.first)
        #expect(room.isListenerHeadTrackingEnabled == isOn)
    }

    @Test func `sound at 44.1 kHz isn't changed in level at 48 kHz`() throws {
        let d = OutputDevice(id: "d", name: "d", isHeadphones: false, channelCount: 2)
        let a = try deviceLevels(.left, on: d, rate: 44_100)[0], b = try deviceLevels(.left, on: d, rate: 48_000)[0]
        #expect(abs(a - b) < a * 0.03)
    }
}
