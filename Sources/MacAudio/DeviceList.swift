import AudioToolbox
import SurroundCore

/// The outputs connected to this Mac, straight from Core Audio.
public enum DeviceList {
    /// Calls back when a device comes, goes, or the Mac's output changes.
    public static func watcher(onChange: @escaping @MainActor @Sendable () -> Void) -> SystemWatcher {
        SystemWatcher([kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice], onChange: onChange)
    }

    public static func connected() -> [OutputDevice] {
        AudioObjectID.system.values(kAudioHardwarePropertyDevices).compactMap(device)
    }

    /// The output chosen in macOS.
    public static func macOutputID() -> String? {
        let id: [AudioObjectID] = AudioObjectID.system.values(kAudioHardwarePropertyDefaultOutputDevice)
        return id.first?.string(kAudioDevicePropertyDeviceUID)
    }

    static func objectID(of deviceID: String) -> AudioObjectID? {
        AudioObjectID.system.values(kAudioHardwarePropertyDevices).first {
            $0.string(kAudioDevicePropertyDeviceUID) == deviceID
        }
    }

    private static func device(_ id: AudioObjectID) -> OutputDevice? {
        let channels = id.outputChannelCount
        let isHidden = id.values(kAudioDevicePropertyIsHidden).first == 1
        guard channels > 0, !isHidden, let uid = id.string(kAudioDevicePropertyDeviceUID),
              !uid.hasPrefix(AppCapture.deviceIDPrefix) else { return nil }
        let name = id.string(kAudioObjectPropertyName) ?? "Unknown output"
        // macOS makes this for apps that play sound; it isn't something to choose.
        guard ![uid, name].contains(where: { $0.hasPrefix("CADefaultDeviceAggregate") }) else { return nil }
        let stereo = id.values(kAudioDevicePropertyPreferredChannelsForStereo, .output).map { Int($0) - 1 }
        return OutputDevice(id: uid, name: name, isHeadphones: isHeadphones(id, name: name), channelCount: channels,
                            speakerChannels: id.speakerChannels, stereoChannels: stereo)
    }

    /// macOS has no plain answer, so this reads what the hardware says it is, then the name.
    /// The listener can correct it.
    private static func isHeadphones(_ id: AudioObjectID, name: String) -> Bool {
        if id.values(kAudioDevicePropertyDataSource, .output).first == fourCharacters("hdpn") { return true }
        let usbHeadphones: UInt32 = 0x0302, usbHeadset: UInt32 = 0x0402
        let terminals = id.values(kAudioDevicePropertyStreams, .output).flatMap { $0.values(kAudioStreamPropertyTerminalType) }
        if terminals.contains(where: { [kAudioStreamTerminalTypeHeadphones, usbHeadphones, usbHeadset].contains($0) }) { return true }
        let words = ["airpods", "headphone", "headset", "earphone", "earpods", "earbud", "buds"]
        return words.contains { name.lowercased().contains($0) }
    }

    private static func fourCharacters(_ text: String) -> UInt32 { text.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
}
