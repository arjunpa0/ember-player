import AudioToolbox
import Foundation
import SurroundCore
import SurroundEngine

public enum CaptureError: LocalizedError {
    case failed(app: String, step: String, status: OSStatus)

    public var errorDescription: String? {
        switch self {
        case .failed(let app, let step, let status): "Couldn't listen to \(app) (\(step), error \(status))."
        }
    }
}

/// Listens to one app and silences the original while it does, so the sound isn't heard twice.
/// The app plays normally again as soon as this stops.
///
/// `@unchecked Sendable`: only the owner calls `stop`; the capture callback uses only `buffer`.
public final class AppCapture: @unchecked Sendable {
    public let buffer: LiveBuffer
    public let isSurround: Bool
    /// The IDs of the devices this makes start with this. They aren't outputs to offer.
    static let deviceIDPrefix = "local.surroundplayer.capture."
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var callback: AudioDeviceIOProcID?
    private let started = ContinuousClock.now

    /// - Parameter loopback: a device the app plays to that has a channel for every speaker. Its
    ///   channels are captured as they are; without it, macOS mixes the app down to stereo.
    /// - Parameter clockDeviceID: a device to take timing from, for Macs where listening alone
    ///   never starts.
    public init(_ app: AudioApp, from loopback: OutputDevice? = nil, clockDeviceID: String? = nil) throws {
        func check(_ status: OSStatus, _ step: String) throws {
            guard status == noErr else { throw CaptureError.failed(app: app.name, step: step, status: status) }
        }
        let description = loopback.map { CATapDescription(processes: app.processes, deviceUID: $0.id, stream: 0) }
            ?? CATapDescription(stereoMixdownOfProcesses: app.processes)
        description.name = "Ember"
        description.isPrivate = true
        // Nobody hears a loopback device, so there is nothing to silence.
        description.muteBehavior = loopback == nil ? .mutedWhenTapped : .unmuted
        var tap = AudioObjectID(kAudioObjectUnknown), device = AudioObjectID(kAudioObjectUnknown)
        try check(AudioHardwareCreateProcessTap(description, &tap), "tap")

        var settings: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Ember capture",
            kAudioAggregateDeviceUIDKey: Self.deviceIDPrefix + UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [
                [kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]
            ],
        ]
        if let clockDeviceID {
            settings[kAudioAggregateDeviceMainSubDeviceKey] = clockDeviceID
            settings[kAudioAggregateDeviceSubDeviceListKey] = [[kAudioSubDeviceUIDKey: clockDeviceID]]
        }
        let status = AudioHardwareCreateAggregateDevice(settings as CFDictionary, &device)
        guard status == noErr else {
            AudioHardwareDestroyProcessTap(tap)
            throw CaptureError.failed(app: app.name, step: "capture device", status: status)
        }
        self.tap = tap
        self.device = device
        let rate = device.nominalSampleRate ?? 0
        let layout = loopback?.speakerLayout ?? .stereo
        isSurround = layout.hasSurrounds
        buffer = LiveBuffer(layout: layout, sampleRate: rate > 0 ? rate : 48_000)

        do {
            try check(AudioDeviceCreateIOProcIDWithBlock(&callback, device, Self.queue, Self.receive(into: buffer, offsets: loopback?.channels(for: layout))), "callback")
            try check(AudioDeviceStart(device, callback), "start")
        } catch {
            stop()
            throw error
        }
    }

    deinit { stop() }

    public func stop() {
        if let callback {
            AudioDeviceStop(device, callback)
            AudioDeviceDestroyIOProcID(device, callback)
        }
        callback = nil
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        device = AudioObjectID(kAudioObjectUnknown)
        tap = AudioObjectID(kAudioObjectUnknown)
    }

    public var age: Duration { .now - started }
    /// The app moved to another sample rate, so this capture no longer fits.
    public var isOutdated: Bool { device.nominalSampleRate.map { $0 > 0 && $0 != buffer.sampleRate } ?? true }

    private static let queue = DispatchQueue(label: "local.surroundplayer.capture", qos: .userInteractive)

    private static func receive(into buffer: LiveBuffer, offsets: [Int]?) -> AudioDeviceIOBlock {
        let mono = [0, 0], stereo = [0, 1]
        let needed = (offsets?.max() ?? 0) + 1
        return { _, input, _, _, _ in
            let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            // The tap is the last stream: a clock device's own inputs would come before it.
            guard let last = list.last(where: { $0.mNumberChannels > 0 }), let data = last.mData else { return }
            let channels = Int(last.mNumberChannels)
            let samples = data.assumingMemoryBound(to: Float.self)
            guard channels >= needed else { return }
            buffer.write(samples, stride: channels, offsets: offsets ?? (channels > 1 ? stereo : mono),
                         count: Int(last.mDataByteSize) / (4 * channels))
        }
    }
}
