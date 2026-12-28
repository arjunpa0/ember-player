import AVFAudio
import SurroundCore
import SurroundEngine

/// Wires the mixer to a device, in the way that suits it: 3D for headphones, mixed down for two
/// speakers, or each channel to its own speaker.
///
/// Its blocks run on the audio thread, so nothing here belongs to the main actor.
enum AudioGraph {
    /// Also used by the tests, without a device.
    static func connect(_ engine: AVAudioEngine, _ mixer: Mixer, _ output: ResolvedOutput,
                        deviceChannels: Int, deviceRate: Double, tracksHead: Bool = false) throws {
        let rate = mixer.source.sampleRate
        switch output.mode {
        case .spatial:
            guard let bed = AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_MPEG_5_1_A) else {
                throw OutputError.unsupported(output.device.name)
            }
            let format = AVAudioFormat(standardFormatWithSampleRate: rate, channelLayout: bed)
            let node = sourceNode(mixer, format: format, channels: Array(0..<6))
            let room = AVAudioEnvironmentNode()
            engine.attach(node)
            engine.attach(room)
            engine.connect(node, to: room, format: format)
            let limiter = limiter()
            engine.attach(limiter)
            engine.connect(room, to: limiter, format: nil)
            engine.connect(limiter, to: engine.mainMixerNode, format: nil)
            node.sourceMode = .ambienceBed
            room.renderingAlgorithm = .auto
            room.outputType = .headphones
            room.isListenerHeadTrackingEnabled = tracksHead
            room.distanceAttenuationParameters.rolloffFactor = 0

        case .mixdown:
            let format = try deviceFormat(rate: rate, channels: deviceChannels, output)
            let node = mixdownNode(mixer, format: format, channels: output.device.stereoChannels)
            let limiter = limiter()
            engine.attach(node)
            if deviceChannels <= 2 {
                engine.attach(limiter)
                engine.connect(node, to: limiter, format: format)
                engine.connect(limiter, to: engine.mainMixerNode, format: format)
            } else {
                engine.connect(node, to: engine.mainMixerNode, format: format)
            }
            engine.connect(engine.mainMixerNode, to: engine.outputNode,
                           format: try deviceFormat(rate: deviceRate, channels: deviceChannels, output))

        case .speakers(let layout):
            // The node has every device channel, so each speaker's sound is already on the right
            // one and nothing further on may remap it.
            let format = try deviceFormat(rate: rate, channels: deviceChannels, output)
            let node = sourceNode(mixer, format: format, channels: output.device.channels(for: layout))
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            engine.connect(engine.mainMixerNode, to: engine.outputNode,
                           format: try deviceFormat(rate: deviceRate, channels: deviceChannels, output))
        }
    }

    /// Speakers that are each just loud enough can add up to too much at one ear.
    private static func limiter() -> AVAudioUnitEffect {
        AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
            componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter,
            componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
    }

    /// 5.1 on two speakers: center, subwoofer and surrounds go to their side 3 dB quieter.
    private static func mixdownNode(_ mixer: Mixer, format: AVAudioFormat, channels: [Int]) -> AVAudioSourceNode {
        let room = ChannelStorage(channels: 6, frames: 1_024)
        return AVAudioSourceNode(format: format) { _, _, frames, list in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            for buffer in buffers { if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) } }
            guard channels.allSatisfy(buffers.indices.contains),
                  let left = buffers[channels[0]].mData?.assumingMemoryBound(to: Float.self),
                  let right = buffers[channels[1]].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let quieter = Float(0.5).squareRoot()
            var done = 0
            while done < Int(frames) {
                let count = min(room.frames, Int(frames) - done)
                mixer.render(count) { room[$0] }
                for i in 0..<count {
                    let middle = room[2][i] + room[3][i]
                    left[done + i] = room[0][i] + quieter * (middle + room[4][i])
                    right[done + i] = room[1][i] + quieter * (middle + room[5][i])
                }
                done += count
            }
            return noErr
        }
    }

    private static func deviceFormat(rate: Double, channels: Int, _ output: ResolvedOutput) throws -> AVAudioFormat {
        if channels <= 2, let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: AVAudioChannelCount(channels)) {
            return format
        }
        guard let layout = AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | UInt32(channels)) else {
            throw OutputError.unsupported(output.device.name)
        }
        return AVAudioFormat(standardFormatWithSampleRate: rate, channelLayout: layout)
    }

    /// `channels` is the node channel for each speaker of the mixer's layout.
    private static func sourceNode(_ mixer: Mixer, format: AVAudioFormat, channels: [Int]) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, frames, list in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            for buffer in buffers { if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) } }
            mixer.render(Int(frames)) { speaker in
                let channel = speaker < channels.count ? channels[speaker] : -1
                guard buffers.indices.contains(channel) else { return nil }
                return buffers[channel].mData?.assumingMemoryBound(to: Float.self)
            }
            return noErr
        }
    }
}
