import AudioToolbox
import Foundation
import SurroundCore
import SurroundEngine

public enum AudioFileError: LocalizedError, Equatable {
    case dts(String)
    case unreadable(String)
    case unknownChannels(String, Int)

    public var errorDescription: String? {
        switch self {
        case .dts(let name): "“\(name)” is DTS, which Ember can't play yet. macOS has no decoder for it."
        case .unreadable(let name): "“\(name)” isn't a sound file that macOS can read, or it is damaged."
        case .unknownChannels(let name, let count): "“\(name)” has \(count) channels, and doesn't say which speakers they are for."
        }
    }
}

/// What a sound file says about itself.
public struct AudioFileInfo: Sendable {
    public var title: String?
    public var artist: String?
    public var artwork: Data?
    /// The kind of file, such as "Dolby Digital".
    public var format: String
    /// The speakers it was made for, such as "5.1".
    public var channels: String
}

/// Decodes the sound files that macOS knows: Dolby Digital (Plus), FLAC, ALAC, AAC, WAV and more.
///
/// `@unchecked Sendable`: see `SoundDecoder`.
public final class AudioFileDecoder: SoundDecoder, @unchecked Sendable {
    /// The files to look for in a folder. Others may still work when they are opened by themselves.
    public static let fileEndings: Set<String> = [
        "ac3", "eac3", "ec3", "flac", "wav", "w64", "rf64", "bw64", "aif", "aiff", "aifc", "caf", "m4a", "mp4", "aac", "mp3", "ogg", "opus",
    ]

    public let info: AudioFileInfo
    public let sampleRate: Double
    public let frameCount: Int
    public var layout: SpeakerLayout { map.layout }

    private let file: ExtAudioFileRef
    private let map: ChannelMap
    private let channelCount: Int
    private var samples: [Float] = []

    public init(_ url: URL) throws {
        let name = url.lastPathComponent
        if try Self.holdsDTS(url) { throw AudioFileError.dts(name) }
        var opened: ExtAudioFileRef?
        guard ExtAudioFileOpenURL(url as CFURL, &opened) == noErr, let file = opened else { throw AudioFileError.unreadable(name) }
        do {
            var format = AudioStreamBasicDescription()
            guard Self.read(file, kExtAudioFileProperty_FileDataFormat, &format), format.mSampleRate > 0 else {
                throw AudioFileError.unreadable(name)
            }
            let count = Int(format.mChannelsPerFrame)
            guard let map = ChannelMap(Self.labels(of: file), channelCount: count) else { throw AudioFileError.unknownChannels(name, count) }
            let frameSize = UInt32(count * MemoryLayout<Float>.size)
            var wanted = AudioStreamBasicDescription(
                mSampleRate: format.mSampleRate, mFormatID: kAudioFormatLinearPCM,
                mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, mBytesPerPacket: frameSize, mFramesPerPacket: 1,
                mBytesPerFrame: frameSize, mChannelsPerFrame: UInt32(count), mBitsPerChannel: 32, mReserved: 0)
            var frames: Int64 = 0
            guard ExtAudioFileSetProperty(file, kExtAudioFileProperty_ClientDataFormat,
                                          UInt32(MemoryLayout.size(ofValue: wanted)), &wanted) == noErr,
                  Self.read(file, kExtAudioFileProperty_FileLengthFrames, &frames), frames > 0 else { throw AudioFileError.unreadable(name) }
            self.file = file
            self.map = map
            channelCount = count
            sampleRate = format.mSampleRate
            frameCount = Int(frames)
            info = Self.info(of: file, format: format, channels: map.name)
        } catch {
            ExtAudioFileDispose(file)
            throw error
        }
    }

    deinit { ExtAudioFileDispose(file) }

    public func seek(to frame: Int) throws {
        guard ExtAudioFileSeek(file, Int64(frame)) == noErr else { throw AudioFileError.unreadable("") }
    }

    public func read(_ count: Int, into channels: ChannelBuffers) throws -> Int {
        if samples.count < count * channelCount { samples = Array(repeating: 0, count: count * channelCount) }
        var frames = UInt32(count)
        let status = samples.withUnsafeMutableBytes { bytes in
            var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(
                mNumberChannels: UInt32(channelCount), mDataByteSize: UInt32(count * channelCount * MemoryLayout<Float>.size),
                mData: bytes.baseAddress))
            return ExtAudioFileRead(file, &frames, &list)
        }
        guard status == noErr else { throw AudioFileError.unreadable("") }
        for channel in channels { channel.update(repeating: 0, count: Int(frames)) }
        samples.withUnsafeBufferPointer { samples in
            for (input, sends) in map.sends.enumerated() {
                for send in sends {
                    let to = channels[send.channel]
                    for frame in 0..<Int(frames) { to[frame] += samples[frame * channelCount + input] * send.gain }
                }
            }
        }
        return Int(frames)
    }

    // MARK: About the file

    private static func read<Value>(_ file: ExtAudioFileRef, _ property: ExtAudioFilePropertyID, _ value: inout Value) -> Bool {
        var size = UInt32(MemoryLayout<Value>.size)
        return withUnsafeMutablePointer(to: &value) { ExtAudioFileGetProperty(file, property, &size, $0) } == noErr
    }

    private static func labels(of file: ExtAudioFileRef) -> [AudioChannelLabel] {
        var size: UInt32 = 0
        guard ExtAudioFileGetPropertyInfo(file, kExtAudioFileProperty_FileChannelLayout, &size, nil) == noErr,
              size >= MemoryLayout<AudioChannelLayout>.offset(of: \.mChannelDescriptions)! else { return [] }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: max(Int(size), MemoryLayout<AudioChannelLayout>.size), alignment: 8)
        defer { raw.deallocate() }
        guard ExtAudioFileGetProperty(file, kExtAudioFileProperty_FileChannelLayout, &size, raw) == noErr else { return [] }
        return channelLabels(in: raw.assumingMemoryBound(to: AudioChannelLayout.self))
    }

    private static func info(of file: ExtAudioFileRef, format: AudioStreamBasicDescription, channels: String) -> AudioFileInfo {
        var info = AudioFileInfo(format: formatName(format.mFormatID), channels: channels)
        var audioFile: AudioFileID?
        guard read(file, kExtAudioFileProperty_AudioFile, &audioFile), let audioFile else { return info }
        var tags: Unmanaged<CFDictionary>?
        var size = UInt32(MemoryLayout.size(ofValue: tags))
        if AudioFileGetProperty(audioFile, kAudioFilePropertyInfoDictionary, &size, &tags) == noErr,
           let tags = tags?.takeRetainedValue() as? [String: Any] {
            func text(_ key: String) -> String? {
                let text = (tags[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                return text?.isEmpty == false ? text : nil
            }
            info.title = text(kAFInfoDictionary_Title)
            info.artist = text(kAFInfoDictionary_Artist)
        }
        var picture: Unmanaged<CFData>?
        size = UInt32(MemoryLayout.size(ofValue: picture))
        if AudioFileGetProperty(audioFile, kAudioFilePropertyAlbumArtwork, &size, &picture) == noErr {
            info.artwork = picture?.takeRetainedValue() as Data?
        }
        return info
    }

    private static func formatName(_ id: AudioFormatID) -> String {
        switch id {
        case kAudioFormatAC3: "Dolby Digital"
        case kAudioFormatEnhancedAC3: "Dolby Digital Plus"
        case kAudioFormatFLAC: "FLAC"
        case kAudioFormatAppleLossless: "Apple Lossless"
        case kAudioFormatLinearPCM: "Uncompressed"
        case kAudioFormatMPEGLayer3: "MP3"
        case kAudioFormatOpus: "Opus"
        case kAudioFormatMPEG4AAC, kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_HE_V2, kAudioFormatMPEG4AAC_LD, kAudioFormatMPEG4AAC_ELD: "AAC"
        default: "Sound file"
        }
    }

    /// Looks for DTS, also inside a WAV file. Those claim to be ordinary stereo, but played as such
    /// they are loud noise.
    private static func holdsDTS(_ url: URL) throws -> Bool {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let start = try handle.read(upToCount: 1 << 16) ?? Data()
        // The mark at the start of every DTS frame: in 16 or 14 bits, either byte order.
        let marks: [[UInt8]] = [[0x7F, 0xFE, 0x80, 0x01], [0xFE, 0x7F, 0x01, 0x80], [0x1F, 0xFF, 0xE8, 0x00], [0xFF, 0x1F, 0x00, 0xE8]]
        return marks.contains { mark in
            guard let first = start.firstRange(of: mark) else { return false }
            return first.lowerBound == 0 || start[first.upperBound...].firstRange(of: mark) != nil
        }
    }
}
