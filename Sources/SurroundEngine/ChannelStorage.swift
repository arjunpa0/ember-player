/// Memory for some channels of sound, freed together.
///
/// `@unchecked Sendable`: whoever owns it decides which one thread touches the samples.
public final class ChannelStorage: @unchecked Sendable {
    public let frames: Int
    public let channels: ChannelBuffers
    private let samples: UnsafeMutablePointer<Float>

    public init(channels count: Int, frames: Int) {
        self.frames = frames
        samples = .allocate(capacity: count * frames)
        samples.initialize(repeating: 0, count: count * frames)
        let list = UnsafeMutableBufferPointer<UnsafeMutablePointer<Float>>.allocate(capacity: count)
        for channel in 0..<count { list.initializeElement(at: channel, to: samples + channel * frames) }
        channels = ChannelBuffers(list)
    }

    deinit {
        channels.deallocate()
        samples.deallocate()
    }

    public subscript(channel: Int) -> UnsafeMutablePointer<Float> { channels[channel] }
}
