import SurroundCore

/// One pointer per channel, each with room for the frames asked for.
public typealias ChannelBuffers = UnsafeBufferPointer<UnsafeMutablePointer<Float>>

/// Anything that makes sound: the Music app, a speaker test, or one that changes another's sound.
public protocol SoundSource: AnyObject, Sendable {
    var layout: SpeakerLayout { get }
    var sampleRate: Double { get }
    /// Writes the next `count` frames to every channel. Called on the audio thread: it must not
    /// allocate or wait.
    func render(_ count: Int, into channels: ChannelBuffers)
}
