import SurroundCore
import Synchronization

/// Plays a source on a speaker layout: folds channels to the speakers that exist, fades at
/// start and stop so there are no clicks, and keeps loud folds from distorting.
///
/// `@unchecked Sendable`: `render` is only called by one audio thread, which owns the plain
/// stored state; everything shared with other threads is atomic or in a mutex.
public final class Mixer: @unchecked Sendable {
    public let source: any SoundSource
    public let output: SpeakerLayout

    private static let blockSize = 1024
    private let matrix: MixMatrix
    private let storage: (inputs: ChannelStorage, outputs: ChannelStorage)
    private var inputs: ChannelBuffers { storage.inputs.channels }
    private var outputs: ChannelBuffers { storage.outputs.channels }
    private let blockPeaks: UnsafeMutableBufferPointer<Float>
    private let speakerGains: UnsafeMutableBufferPointer<Float>
    /// How loud each output channel is over the last moments, before its speaker is switched.
    private let power: UnsafeMutableBufferPointer<Float>
    private let powerSpeed: Float
    private var boostGain: Float = 1
    private var fade: Float = 0
    private var limit: Float = 1
    private let fadeStep: Float
    private let limitRecovery: Float

    private let wantedBoost: Atomic<UInt32>
    private let heldBoost = Atomic(Float(1).bitPattern)
    /// Boosted sound gets at most this much louder than the whole song is without it (+6 dB).
    private static let mostAboveSong: Float = 2
    private let isOpen = Atomic(true)
    private let faded = Atomic(false)
    /// One bit per output channel.
    private let mutedChannels: Atomic<UInt64>
    private let peaks: Mutex<[Float]>
    /// One bit per output channel that was sent sound, also while its speaker is off.
    private let sounding = Atomic<UInt64>(0)
    /// −60 dB. Below this nobody notices a speaker.
    private static let audible: Float = 0.001

    public init(source: any SoundSource, output: SpeakerLayout, muted: Set<Speaker> = [], boost: Float = 1) {
        self.source = source
        self.output = output
        matrix = .playing(source.layout, on: output)
        storage = (ChannelStorage(channels: source.layout.channelCount, frames: Self.blockSize),
                   ChannelStorage(channels: output.channelCount, frames: Self.blockSize))
        blockPeaks = .allocate(capacity: output.channelCount)
        blockPeaks.initialize(repeating: 0)
        mutedChannels = Atomic(Self.bits(muted, output))
        speakerGains = .allocate(capacity: output.channelCount)
        _ = speakerGains.initialize(from: output.speakers.map { muted.contains($0) ? 0 : 1 })
        power = .allocate(capacity: output.channelCount)
        power.initialize(repeating: 0)
        powerSpeed = Float(1 / (0.4 * source.sampleRate))
        wantedBoost = Atomic(boost.bitPattern)
        peaks = Mutex(Array(repeating: 0, count: output.channelCount))
        fadeStep = Float(1 / (0.008 * source.sampleRate))
        limitRecovery = Float(1 / (0.15 * source.sampleRate))
    }

    deinit {
        blockPeaks.deallocate()
        speakerGains.deallocate()
        power.deallocate()
    }

    /// Turns speakers off without a click. Their sound is not moved to the others.
    public func mute(_ speakers: Set<Speaker>) {
        mutedChannels.store(Self.bits(speakers, output), ordering: .relaxed)
    }

    private static func bits(_ speakers: Set<Speaker>, _ output: SpeakerLayout) -> UInt64 {
        speakers.compactMap(output.channel(of:)).reduce(0) { $0 | 1 << UInt64($1) }
    }

    /// Makes everything louder by this factor, 1 or more, but never lets turning on more speakers
    /// turn into a sudden blast: see `appliedBoost`.
    public func boost(by factor: Float) { wantedBoost.store(max(1, factor).bitPattern, ordering: .relaxed) }
    /// The factor used now. Lower than asked for when that would be much louder than the song.
    public var appliedBoost: Float { Float(bitPattern: heldBoost.load(ordering: .relaxed)) }

    /// Starts fading out. `isSilent` turns true when it's done, and the source is then left alone.
    public func close() { isOpen.store(false, ordering: .relaxed) }
    public var isSilent: Bool { faded.load(ordering: .relaxed) }

    /// The loudest sample per speaker since the last call.
    public func takePeaks() -> [Float] {
        peaks.withLock { peaks in
            let taken = peaks.map { $0 }
            for i in peaks.indices { peaks[i] = 0 }
            return taken
        }
    }

    /// The speakers that were sent audible sound since the last call, whether they are on or off.
    public func takeSounding() -> Set<Speaker> {
        let bits = sounding.exchange(0, ordering: .relaxed)
        return Set(output.speakers.enumerated().filter { bits & (1 << UInt64($0.offset)) != 0 }.map(\.element))
    }

    /// Renders on the audio thread. `destination` gives the buffer for each speaker of `output`.
    public func render(_ total: Int, to destination: (Int) -> UnsafeMutablePointer<Float>?) {
        var done = 0
        while done < total {
            let count = min(Self.blockSize, total - done)
            renderBlock(count)
            for channel in 0..<outputs.count {
                if let target = destination(channel) { (target + done).update(from: outputs[channel], count: count) }
            }
            done += count
        }
    }

    private func renderBlock(_ count: Int) {
        let open = isOpen.load(ordering: .relaxed)
        for channel in outputs { channel.update(repeating: 0, count: count) }
        guard open || fade > 0 else {
            faded.store(true, ordering: .relaxed)
            return
        }
        source.render(count, into: inputs)
        fold(count)
        let muted = mutedChannels.load(ordering: .relaxed)
        measureAndMute(count, muted: muted)
        applyBoost(count, muted: muted)
        limitAndFade(count, isOpen: open)
        reportPeaks(count)
    }

    /// Sends each channel of the source to the speakers that play it.
    private func fold(_ count: Int) {
        for o in 0..<outputs.count {
            for i in 0..<inputs.count {
                let gain = matrix[output: o, input: i]
                guard gain != 0 else { continue }
                let from = inputs[i], to = outputs[o]
                for frame in 0..<count { to[frame] += from[frame] * gain }
            }
        }
    }

    /// Notes how loud each speaker's sound is, then fades the ones that are off.
    private func measureAndMute(_ count: Int, muted: UInt64) {
        var sent: UInt64 = 0
        for (i, channel) in outputs.enumerated() {
            var peak: Float = 0, energy: Float = 0
            for frame in 0..<count {
                peak = max(peak, abs(channel[frame]))
                energy += channel[frame] * channel[frame]
            }
            if peak > Self.audible { sent |= 1 << UInt64(i) }
            power[i] += (energy / Float(count) - power[i]) * min(1, Float(count) * powerSpeed)

            let target: Float = muted & (1 << UInt64(i)) == 0 ? 1 : 0
            guard speakerGains[i] != 1 || target != 1 else { continue }
            var gain = speakerGains[i]
            for frame in 0..<count {
                gain = target > gain ? min(target, gain + fadeStep) : max(target, gain - fadeStep)
                channel[frame] *= gain
            }
            speakerGains[i] = gain
        }
        sounding.bitwiseOr(sent, ordering: .relaxed)
    }

    /// Makes the sound louder, but not by more than `mostAboveSong` allows.
    private func applyBoost(_ count: Int, muted: UInt64) {
        var whole: Float = 0, heard: Float = 0
        for i in power.indices {
            whole += power[i]
            if muted & (1 << UInt64(i)) == 0 { heard += power[i] }
        }
        var target = Float(bitPattern: wantedBoost.load(ordering: .relaxed))
        // Uses which speakers are on at this moment, so it acts together with the switch.
        // In silence nothing is known, so it doesn't rise: the next sound may be loud.
        target = min(target, heard > 1e-10 ? Self.mostAboveSong * (whole / heard).squareRoot() : boostGain)
        heldBoost.store(target.bitPattern, ordering: .relaxed)
        guard boostGain != 1 || target != 1 else { return }
        for frame in 0..<count {
            // Down as fast as a speaker comes on, up gently.
            boostGain = target > boostGain ? min(target, boostGain + fadeStep) : max(target, boostGain - fadeStep * 10)
            for channel in outputs { channel[frame] *= boostGain }
        }
    }

    /// Keeps the sound within full scale, and fades at the start and the end.
    private func limitAndFade(_ count: Int, isOpen: Bool) {
        for frame in 0..<count {
            var peak: Float = 0
            for channel in outputs { peak = max(peak, abs(channel[frame])) }
            // All speakers turn down together, so the picture doesn't shift. Below full scale
            // this does nothing at all.
            limit = min(limit + limitRecovery, peak > 1 ? 1 / peak : 1)
            fade = isOpen ? min(1, fade + fadeStep) : max(0, fade - fadeStep)
            let gain = limit * fade
            for channel in outputs { channel[frame] *= gain }
        }
    }

    /// Hands the loudest samples over to the screen.
    private func reportPeaks(_ count: Int) {
        for (i, channel) in outputs.enumerated() {
            for frame in 0..<count { blockPeaks[i] = max(blockPeaks[i], abs(channel[frame])) }
        }
        // Never wait for the screen: if it is reading, hand the peaks over next time.
        _ = peaks.withLockIfAvailable { peaks in
            for i in peaks.indices {
                peaks[i] = max(peaks[i], blockPeaks[i])
                blockPeaks[i] = 0
            }
        }
    }
}
