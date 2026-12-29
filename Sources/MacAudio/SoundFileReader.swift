import Foundation
import SurroundEngine

/// Opens sound files, with the decoder that fits.
public enum SoundFileReader {
    /// The files to look for in a folder. Others may still work when they are opened by themselves.
    public static let endings: Set<String> = [
        "ac3", "eac3", "ec3", "dts", "dtshd", "flac", "wav", "w64", "rf64", "bw64", "aif", "aiff", "aifc", "caf", "m4a", "mp4", "aac", "mp3",
        "ogg", "opus",
    ]

    public static func open(_ url: URL) throws -> any FileDecoder {
        // Before macOS gets it: DTS in a WAV file claims to be ordinary stereo, but played as such it is loud noise.
        if let packets = try DTSPackets(url) { return try DTSFileDecoder(packets, name: url.lastPathComponent) }
        return try AudioFileDecoder(url)
    }
}

public protocol FileDecoder: SoundDecoder {
    var info: AudioFileInfo { get }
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

public enum AudioFileError: LocalizedError, Equatable {
    case unreadable(String)
    case unknownChannels(String, Int)

    public var errorDescription: String? {
        switch self {
        case .unreadable(let name): "“\(name)” isn't a sound file that Ember can read, or it is damaged."
        case .unknownChannels(let name, let count): "“\(name)” has \(count) channels, and doesn't say which speakers they are for."
        }
    }
}
