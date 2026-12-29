import Foundation
import SurroundCore
import Synchronization
import Testing
@testable import SurroundEngine

/// Every sample says which frame it is, so a wrong place is easy to see.
private final class CountingDecoder: SoundDecoder {
    let layout = SpeakerLayout.stereo
    let sampleRate = 48_000.0
    let frameCount: Int
    private let failsAt: Int
    private let next = Atomic(0)

    init(_ frameCount: Int, failsAt: Int = .max) {
        self.frameCount = frameCount
        self.failsAt = failsAt
    }

    static func sample(_ frame: Int) -> Float { Float(frame) / 1_000_000 }

    func read(_ count: Int, into channels: ChannelBuffers) throws -> Int {
        let start = next.load(ordering: .relaxed), frames = min(count, frameCount - start)
        if start + frames > failsAt { throw CocoaError(.fileReadCorruptFile) }
        for channel in channels { for i in 0..<max(0, frames) { channel[i] = Self.sample(start + i) } }
        next.store(start + max(0, frames), ordering: .relaxed)
        return max(0, frames)
    }

    func seek(to frame: Int) throws { next.store(frame, ordering: .relaxed) }
}

@Suite struct RecordedSoundTests {
    private let out = ChannelStorage(channels: 2, frames: 512)

    /// Renders until something is true, as the audio thread would, only faster.
    private func render(_ sound: RecordedSound, until isDone: () -> Bool) throws {
        for _ in 0..<5_000 where !isDone() {
            sound.render(512, into: out.channels)
            usleep(200)
        }
        try #require(isDone())
    }

    @Test func `it plays every frame once, in order, to the end`() throws {
        let length = 300_000
        let sound = RecordedSound(CountingDecoder(length))
        var heard: [Float] = []
        for _ in 0..<20_000 where !sound.isFinished {
            // Waiting for the decoder keeps silence out of this test.
            usleep(1_000)
            sound.render(512, into: out.channels)
            heard += (0..<512).map { out[0][$0] }
        }
        #expect(sound.isFinished && sound.position == length)
        let first = try #require(heard.firstIndex { $0 >= CountingDecoder.sample(256) })
        for i in stride(from: 0, to: length - 1_000, by: 997) {
            #expect(heard[first + i] == CountingDecoder.sample(256 + i))
        }
    }

    @Test func `a jump is shown at once and lands exactly`() throws {
        let sound = RecordedSound(CountingDecoder(1_000_000))
        try render(sound) { sound.position > 5_000 }
        sound.seek(to: 700_000)
        #expect(sound.position == 700_000)
        try render(sound) { sound.position >= 700_000 + 2_048 && sound.position < 800_000 }
        #expect(out[0][511] == CountingDecoder.sample(sound.position - 1))
        sound.seek(to: 10)
        try render(sound) { sound.position >= 2_048 && sound.position < 100_000 }
        #expect(out[1][511] == CountingDecoder.sample(sound.position - 1))
    }

    @Test func `after the end it can start again`() throws {
        let sound = RecordedSound(CountingDecoder(20_000))
        try render(sound) { sound.isFinished }
        sound.seek(to: 0)
        #expect(!sound.isFinished && sound.position == 0)
        try render(sound) { sound.isFinished }
        sound.seek(to: 99_999_999)
        #expect(sound.position == 20_000)
        try render(sound) { sound.isFinished }
    }

    @Test func `jumps and the end don't click`() throws {
        let sound = RecordedSound(CountingDecoder(1_000_000))
        try render(sound) { sound.position > 5_000 }
        var before = out[0][511], step: Float = 0
        for target in [900_000, 100, 500_000] {
            sound.seek(to: target)
            for _ in 0..<20 {
                sound.render(512, into: out.channels)
                for i in 0..<512 { step = max(step, abs(out[0][i] - before)); before = out[0][i] }
                usleep(500)
            }
        }
        #expect(step < 0.01)
    }

    @Test func `a damaged file ends early instead of hanging`() throws {
        let sound = RecordedSound(CountingDecoder(100_000, failsAt: 30_000))
        try render(sound) { sound.isFinished }
        #expect(sound.hasFailed && sound.position > 20_000 && sound.position < 30_000)
    }

    @Test func `the decoding thread ends with the sound`() throws {
        weak var decoder: CountingDecoder?
        do {
            let new = CountingDecoder(1_000_000)
            decoder = new
            _ = RecordedSound(new)
        }
        for _ in 0..<100 where decoder != nil { usleep(20_000) }
        #expect(decoder == nil)
    }
}
