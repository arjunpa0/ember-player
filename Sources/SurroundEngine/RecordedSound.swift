import Foundation
import SurroundCore
import Synchronization

/// Reads a recording piece by piece. After it is made, only one thread uses it.
public protocol SoundDecoder: AnyObject, Sendable {
    var layout: SpeakerLayout { get }
    var sampleRate: Double { get }
    var frameCount: Int { get }
    /// Writes up to `count` frames and returns how many. 0 is the end.
    func read(_ count: Int, into channels: ChannelBuffers) throws -> Int
    func seek(to frame: Int) throws
}

/// A recording that can be played from any place.
///
/// Decoding takes time and memory, so a thread of its own does it ahead of time. The audio thread
/// only copies. After a jump, what was decoded for the old place is skipped.
///
/// `@unchecked Sendable`: the decoding thread writes and the audio thread renders. Each owns its
/// side; they share only atomics, and samples are published by the release/acquire pair on `written`.
public final class RecordedSound: SoundSource, @unchecked Sendable {
    public let layout: SpeakerLayout
    public let sampleRate: Double
    public let frameCount: Int

    private static let capacity = 1 << 17
    private static let mask = capacity - 1
    private static let pieceFrames = 4_096
    private static let fadeFrames = 256

    private let storage: ChannelStorage
    private let written = Atomic(0)
    private let consumed = Atomic(0)

    // Every jump has a number: asked for by the listener, then done by the decoder, then heard.
    private let askedJump = Atomic(0)
    private let askedFrame = Atomic(0)
    private let doneJump = Atomic(0)
    private let heardJump = Atomic(0)
    /// Where in the storage the last jump begins, and the frame of the recording that is there.
    private let jumpStart = Atomic(0)
    private let jumpFrame = Atomic(0)
    /// The jump after which everything up to the end is decoded; negative if none.
    private let endedJump = Atomic(-1)
    private let playedFrame = Atomic(0)
    private let failed = Atomic(false)

    // Owned by the audio thread.
    private var hasSound = false
    private var frameOffset = 0
    private var fade = 0
    private let last: UnsafeMutableBufferPointer<Float>

    private let wake = DispatchSemaphore(value: 0)

    public init(_ decoder: any SoundDecoder) {
        layout = decoder.layout
        sampleRate = decoder.sampleRate
        frameCount = decoder.frameCount
        storage = ChannelStorage(channels: decoder.layout.channelCount, frames: Self.capacity)
        last = .allocate(capacity: decoder.layout.channelCount)
        last.initialize(repeating: 0)

        // Holds this sound only while it works, so that the thread ends when nobody needs the sound.
        let thread = Thread { [weak self, wake] in
            let piece = ChannelStorage(channels: decoder.layout.channelCount, frames: Self.pieceFrames)
            while true {
                guard let isBusy = self?.decode(decoder, piece) else { return }
                if !isBusy { _ = wake.wait(timeout: .now() + 0.1) }
            }
        }
        thread.name = "Ember decoder"
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    deinit {
        wake.signal()
        last.deallocate()
    }

    /// The frame that is heard now, or that will be heard first.
    public var position: Int {
        let isThere = heardJump.load(ordering: .acquiring) == askedJump.load(ordering: .relaxed)
        return isThere ? playedFrame.load(ordering: .relaxed) : askedFrame.load(ordering: .relaxed)
    }

    /// Everything was heard.
    public var isFinished: Bool {
        let jump = askedJump.load(ordering: .relaxed)
        return endedJump.load(ordering: .acquiring) == jump && heardJump.load(ordering: .acquiring) == jump
            && consumed.load(ordering: .relaxed) == written.load(ordering: .relaxed)
    }

    /// The rest couldn't be decoded, so it counts as finished there.
    public var hasFailed: Bool { failed.load(ordering: .relaxed) }

    /// Call it from one thread only.
    public func seek(to frame: Int) {
        askedFrame.store(min(max(0, frame), frameCount), ordering: .relaxed)
        askedJump.add(1, ordering: .releasing)
        wake.signal()
    }

    // MARK: The decoding thread

    /// Decodes one piece. Returns whether there may be more to do right away.
    private func decode(_ decoder: any SoundDecoder, _ piece: ChannelStorage) -> Bool {
        let start = written.load(ordering: .relaxed)
        let jump = askedJump.load(ordering: .acquiring)
        do {
            if jump != doneJump.load(ordering: .relaxed) {
                let frame = askedFrame.load(ordering: .relaxed)
                try decoder.seek(to: frame)
                jumpFrame.store(frame, ordering: .relaxed)
                jumpStart.store(start, ordering: .relaxed)
                doneJump.store(jump, ordering: .releasing)
            }
            guard endedJump.load(ordering: .relaxed) != jump,
                  Self.capacity - (start - consumed.load(ordering: .acquiring)) >= Self.pieceFrames else { return false }
            let count = try decoder.read(Self.pieceFrames, into: piece.channels)
            guard count > 0 else {
                endedJump.store(jump, ordering: .releasing)
                return false
            }
            for (from, to) in zip(piece.channels, storage.channels) {
                let place = start & Self.mask, first = min(count, Self.capacity - place)
                (to + place).update(from: from, count: first)
                to.update(from: from + first, count: count - first)
            }
            written.store(start + count, ordering: .releasing)
            return true
        } catch {
            failed.store(true, ordering: .relaxed)
            doneJump.store(jump, ordering: .releasing)
            endedJump.store(jump, ordering: .releasing)
            return false
        }
    }

    // MARK: The audio thread

    public func render(_ count: Int, into output: ChannelBuffers) {
        var place = consumed.load(ordering: .relaxed)
        let jump = doneJump.load(ordering: .acquiring)
        if jump != heardJump.load(ordering: .relaxed) {
            place = max(place, jumpStart.load(ordering: .relaxed))
            frameOffset = jumpFrame.load(ordering: .relaxed) - place
            fade = Self.fadeFrames
        }
        let frames = min(count, written.load(ordering: .acquiring) - place)
        if hasSound != (frames > 0) { fade = Self.fadeFrames }
        copy(frames, from: place, into: output, at: 0)
        if frames < count {
            if frames > 0 { fade = Self.fadeFrames }
            silence(output, from: frames, count)
        }
        hasSound = frames == count
        place += frames
        consumed.store(place, ordering: .releasing)
        playedFrame.store(place + frameOffset, ordering: .relaxed)
        heardJump.store(jump, ordering: .releasing)
    }

    private func copy(_ frames: Int, from place: Int, into output: ChannelBuffers, at start: Int) {
        guard frames > 0 else { return }
        let first = min(frames, Self.capacity - place & Self.mask)
        for (c, channel) in storage.channels.enumerated() {
            (output[c] + start).update(from: channel + place & Self.mask, count: first)
            (output[c] + start + first).update(from: channel, count: frames - first)
        }
        blend(output, from: start, start + frames)
    }

    private func silence(_ output: ChannelBuffers, from start: Int, _ end: Int) {
        for channel in output { (channel + start).update(repeating: 0, count: end - start) }
        blend(output, from: start, end)
    }

    /// Leads from the last sample that was heard into the new sound, so that nothing clicks.
    private func blend(_ output: ChannelBuffers, from start: Int, _ end: Int) {
        let faded = min(fade, end - start)
        for (c, channel) in output.enumerated() {
            for i in 0..<faded {
                channel[start + i] += (last[c] - channel[start + i]) * Float(fade - i) / Float(Self.fadeFrames)
            }
        }
        fade -= faded
        if fade == 0 { for (c, channel) in output.enumerated() { last[c] = channel[end - 1] } }
    }
}
