import AVFAudio
import SurroundCore
import SurroundEngine
@testable import MacAudio
import Testing

/// One click on one speaker, after the start-up fade.
private final class Click: SoundSource, @unchecked Sendable {
    static let frame = 9_600
    let layout = SpeakerLayout.surround51
    let sampleRate = 48_000.0
    private let channel: Int
    private var position = 0
    init(_ speaker: Speaker) { channel = SpeakerLayout.surround51.channel(of: speaker)! }
    func render(_ count: Int, into channels: ChannelBuffers) {
        for c in channels { c.update(repeating: 0, count: count) }
        if (position..<position + count).contains(Self.frame) { channels[channel][Self.frame - position] = 0.9 }
        position += count
    }
}

/// When a click on each speaker reaches the nearer ear, in milliseconds after it was played.
private func arrival(_ speaker: Speaker) throws -> (first: Double, peak: Double) {
    let device = OutputDevice(id: "d", name: "d", isHeadphones: true, channelCount: 2)
    let output = try #require(OutputPreferences().resolve(connected: [device], macOutputID: "d"))
    let engine = AVAudioEngine()
    try engine.enableManualRenderingMode(.offline, format: AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!, maximumFrameCount: 512)
    try AudioGraph.connect(engine, Mixer(source: Click(speaker), output: .surround51), output, deviceChannels: 2, deviceRate: 48_000)
    try engine.start()
    defer { engine.stop() }
    let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 512)!
    var loud: [Float] = []
    while loud.count < 24_000 {
        try #require(try engine.renderOffline(512, to: buffer) == .success)
        for i in 0..<Int(buffer.frameLength) { loud.append(max(abs(buffer.floatChannelData![0][i]), abs(buffer.floatChannelData![1][i]))) }
    }
    let top = loud.max()!
    let first = loud.firstIndex { $0 > top * 0.25 }!, peak = loud.firstIndex(of: top)!
    return (Double(first - Click.frame) / 48, Double(peak - Click.frame) / 48)
}

@Suite(.serialized) struct TimingTests {
    @Test func `3D sound keeps the speakers in time with each other`() throws {
        let speakers: [Speaker] = [.left, .right, .center, .surroundLeft, .surroundRight]
        let times = try speakers.map(arrival)
        let first = times.map(\.first)
        #expect(first.max()! - first.min()! < 1)
    }
}
