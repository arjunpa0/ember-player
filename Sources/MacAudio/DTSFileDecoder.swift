import AudioToolbox
import DTS
import Foundation
import SurroundCore
import SurroundEngine

/// Decodes DTS, which macOS can't, with FFmpeg's decoder.
///
/// `@unchecked Sendable`: see `SoundDecoder`.
final class DTSFileDecoder: FileDecoder, @unchecked Sendable {
    let info: AudioFileInfo
    let layout: SpeakerLayout
    let sampleRate: Double
    let frameCount: Int

    /// Decoding depends on what came before, so after a jump it starts this many packets early.
    private static let runUp = 3

    private let packets: DTSPackets
    private let stream: OpaquePointer
    private let packetFrames: Int
    private var next = 0
    private var map: (labels: [AudioChannelLabel], map: ChannelMap)
    /// The packet that is being read, for each channel of `layout`.
    private let decoded: ChannelStorage
    private var used: Int
    private var samples: [Float]

    init(_ packets: DTSPackets, name: String) throws {
        guard let stream = dts_open() else { throw AudioFileError.unreadable(name) }
        do {
            // DTS-HD can begin with a packet that is simpler than the others, so the last of a few counts.
            var block: DTSBlock?, labels: [AudioChannelLabel] = []
            for index in 0..<min(packets.places.count, 32) {
                var new = DTSBlock()
                guard Self.decode(packets, index, stream, &new), new.frames > 0, new.sampleRate > 0 else { continue }
                block = new
                labels = Self.labels(stream, new)
                if index >= Self.runUp { break }
            }
            guard let block else { throw AudioFileError.unreadable(name) }
            let count = Int(block.channels)
            guard let map = ChannelMap(labels, channelCount: count) else { throw AudioFileError.unknownChannels(name, count) }
            self.packets = packets
            self.stream = stream
            self.map = (labels, map)
            layout = map.layout
            sampleRate = Double(block.sampleRate)
            packetFrames = Int(block.frames)
            frameCount = packets.places.count * packetFrames
            decoded = ChannelStorage(channels: map.layout.channelCount, frames: packetFrames)
            samples = Array(repeating: 0, count: packetFrames)
            used = packetFrames
            info = AudioFileInfo(format: Self.name(of: block.profile), channels: map.name)
            dts_flush(stream)
        } catch {
            dts_close(stream)
            throw error
        }
    }

    deinit { dts_close(stream) }

    func seek(to frame: Int) throws {
        let packet = frame / packetFrames
        dts_flush(stream)
        next = max(0, packet - Self.runUp)
        while next < min(packet, packets.places.count) {
            var block = DTSBlock()
            _ = Self.decode(packets, next, stream, &block)
            next += 1
        }
        used = packetFrames
        if frame % packetFrames > 0, decodeNext() { used = frame % packetFrames }
    }

    func read(_ count: Int, into channels: ChannelBuffers) throws -> Int {
        var done = 0
        while done < count {
            if used == packetFrames, !decodeNext() { break }
            let frames = min(count - done, packetFrames - used)
            for (from, to) in zip(decoded.channels, channels) { (to + done).update(from: from + used, count: frames) }
            used += frames
            done += frames
        }
        return done
    }

    /// Decodes a packet into `decoded`. A damaged one becomes silence, so that the rest stays in time.
    /// Returns whether there was one.
    private func decodeNext() -> Bool {
        guard next < packets.places.count else { return false }
        for channel in decoded.channels { channel.update(repeating: 0, count: packetFrames) }
        var block = DTSBlock()
        let worked = Self.decode(packets, next, stream, &block)
        next += 1
        used = 0
        guard worked, Double(block.sampleRate) == sampleRate, block.frames > 0 else { return true }

        let labels = Self.labels(stream, block)
        if labels != map.labels {
            guard let new = ChannelMap(labels, channelCount: labels.count) else { return true }
            map = (labels, new)
        }
        if samples.count < block.frames { samples = Array(repeating: 0, count: Int(block.frames)) }
        let frames = min(Int(block.frames), packetFrames)
        for (channel, sends) in map.map.sends.enumerated() where !sends.isEmpty {
            dts_copy(stream, Int32(channel), &samples)
            for send in sends {
                guard let place = layout.channel(of: map.map.layout.speakers[send.channel]) else { continue }
                let to = decoded[place]
                samples.withUnsafeBufferPointer { samples in for i in 0..<frames { to[i] += samples[i] * send.gain } }
            }
        }
        return true
    }

    private static func decode(_ packets: DTSPackets, _ index: Int, _ stream: OpaquePointer, _ block: inout DTSBlock) -> Bool {
        let place = packets.places[index]
        return packets.data.withUnsafeBytes { bytes in
            dts_decode(stream, bytes.baseAddress!.advanced(by: place.lowerBound).assumingMemoryBound(to: UInt8.self), Int32(place.count), &block) != 0
        }
    }

    /// Core Audio numbers its speakers as WAV files do, only from 1.
    private static func labels(_ stream: OpaquePointer, _ block: DTSBlock) -> [AudioChannelLabel] {
        (0..<block.channels).map { channel in
            let speaker = dts_speaker(stream, channel)
            return 0..<18 ~= speaker ? AudioChannelLabel(speaker + 1) : kAudioChannelLabel_Unknown
        }
    }

    private static func name(of profile: Int32) -> String {
        switch profile {
        case Int32(DTS_ES): "DTS-ES"
        case Int32(DTS_96_24): "DTS 96/24"
        case Int32(DTS_HD_HIGH_RESOLUTION): "DTS-HD High Resolution"
        case Int32(DTS_EXPRESS): "DTS Express"
        // The numbers after it are DTS:X, which has this inside. Its objects aren't decoded.
        case Int32(DTS_HD_MASTER)..<Int32(DTS_EXPRESS), Int32(DTS_EXPRESS + 1)...Int32(DTS_EXPRESS + 9): "DTS-HD Master Audio"
        default: "DTS"
        }
    }
}
