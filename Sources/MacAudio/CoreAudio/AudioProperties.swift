import AudioToolbox
import SurroundCore

enum PropertyScope: Sendable { case global, output }

extension AudioObjectPropertyAddress {
    init(_ selector: AudioObjectPropertySelector, _ scope: PropertyScope) {
        self.init(mSelector: selector,
                  mScope: scope == .global ? kAudioObjectPropertyScopeGlobal : kAudioObjectPropertyScopeOutput,
                  mElement: kAudioObjectPropertyElementMain)
    }
}

extension AudioObjectID {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    /// A property made of 32-bit values; empty if the object doesn't have it.
    func values(_ selector: AudioObjectPropertySelector, _ scope: PropertyScope = .global) -> [UInt32] {
        withRawProperty(selector, scope) { raw, size in
            Array(UnsafeRawBufferPointer(start: raw, count: size).bindMemory(to: UInt32.self))
        } ?? []
    }

    func string(_ selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(selector, .global)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(self, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    var nominalSampleRate: Double? {
        withRawProperty(kAudioDevicePropertyNominalSampleRate, .global) { raw, _ in raw.load(as: Float64.self) }
    }

    var outputChannelCount: Int {
        withRawProperty(kAudioDevicePropertyStreamConfiguration, .output) { raw, _ in
            UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
                .reduce(0) { $0 + Int($1.mNumberChannels) }
        } ?? 0
    }

    var speakerChannels: [Speaker: Int] {
        withRawProperty(kAudioDevicePropertyPreferredChannelLayout, .output) { raw, _ in
            let list = speakers(in: raw.assumingMemoryBound(to: AudioChannelLayout.self))
            let pairs = list.enumerated().compactMap { index, speaker in speaker.map { ($0, index) } }
            return Dictionary(pairs, uniquingKeysWith: { first, _ in first })
        } ?? [:]
    }

    /// Returns whether it worked.
    func setValue<T: BitwiseCopyable>(_ value: T, _ selector: AudioObjectPropertySelector, _ scope: PropertyScope = .global) -> Bool {
        var address = AudioObjectPropertyAddress(selector, scope)
        var value = value
        return AudioObjectSetPropertyData(self, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value) == noErr
    }

    /// 0…1; `nil` if the device has no volume control.
    var volume: Float? {
        withRawProperty(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, .output) { raw, _ in raw.load(as: Float.self) }
    }
    func setVolume(_ volume: Float) {
        _ = setValue(volume, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, .output)
    }
    var isMuted: Bool { values(kAudioDevicePropertyMute, .output).first == 1 }
    func setMuted(_ isMuted: Bool) { _ = setValue(UInt32(isMuted ? 1 : 0), kAudioDevicePropertyMute, .output) }

    /// Tells macOS which speaker each of the first channels is; the rest are unused.
    func setSpeakers(_ layout: SpeakerLayout) {
        let count = Swift.max(outputChannelCount, layout.channelCount)
        let first = MemoryLayout<AudioChannelLayout>.offset(of: \.mChannelDescriptions)!
        let size = first + count * MemoryLayout<AudioChannelDescription>.stride
        let raw = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 16)
        defer { raw.deallocate() }
        raw.initializeMemory(as: UInt8.self, repeating: 0, count: size)
        let header = raw.assumingMemoryBound(to: AudioChannelLayout.self)
        header.pointee.mChannelLayoutTag = kAudioChannelLayoutTag_UseChannelDescriptions
        header.pointee.mNumberChannelDescriptions = UInt32(count)
        let list = (raw + first).assumingMemoryBound(to: AudioChannelDescription.self)
        for i in 0..<count {
            list[i].mChannelLabel = i < layout.channelCount ? layout.speakers[i].label : kAudioChannelLabel_Unused
        }
        var address = AudioObjectPropertyAddress(kAudioDevicePropertyPreferredChannelLayout, .output)
        AudioObjectSetPropertyData(self, &address, 0, nil, UInt32(size), raw)
    }

    private func withRawProperty<T>(_ selector: AudioObjectPropertySelector, _ scope: PropertyScope,
                                    _ read: (UnsafeMutableRawPointer, Int) -> T) -> T? {
        var address = AudioObjectPropertyAddress(selector, scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(self, &address, 0, nil, &size) == noErr, size > 0 else { return nil }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: 16)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(self, &address, 0, nil, &size, raw) == noErr else { return nil }
        return read(raw, Int(size))
    }
}
