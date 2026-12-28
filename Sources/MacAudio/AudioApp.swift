import AudioToolbox

/// An app whose sound we can listen to.
public struct AudioApp: Sendable {
    public let name: String
    public let bundleID: String

    public init(name: String, bundleID: String) {
        self.name = name
        self.bundleID = bundleID
    }

    /// Calls back when any app starts or stops being able to make sound.
    public static func watcher(onChange: @escaping @MainActor @Sendable () -> Void) -> SystemWatcher {
        SystemWatcher([kAudioHardwarePropertyProcessObjectList], onChange: onChange)
    }

    /// macOS knows this app as something that can make sound.
    public var isAvailable: Bool { !processes.isEmpty }
    /// It has an output open now. It may still be playing silence.
    public var isUsingSound: Bool {
        processes.contains { $0.values(kAudioProcessPropertyIsRunningOutput).first == 1 }
    }

    /// Whether any other app than these plays to the Mac's output. Alert sounds of macOS don't count,
    /// and neither do apps that play to an output of their own choice, as they are heard anyway.
    public static func isAnyPlaying(except ignored: [String]) -> Bool {
        let macOutput: [AudioObjectID] = AudioObjectID.system.values(kAudioHardwarePropertyDefaultOutputDevice)
        let ignored = Set((ignored + ["com.apple.systemsoundserverd", "com.apple.PowerChime", "com.apple.controlcenter"]).map { $0.lowercased() })
        return AudioObjectID.system.values(kAudioHardwarePropertyProcessObjectList).contains { process in
            process.values(kAudioProcessPropertyIsRunningOutput).first == 1
                && !Set(process.values(kAudioProcessPropertyDevices, .output)).isDisjoint(with: macOutput)
                && !ignored.contains(process.string(kAudioProcessPropertyBundleID)?.lowercased() ?? "")
        }
    }

    var processes: [AudioObjectID] {
        AudioObjectID.system.values(kAudioHardwarePropertyProcessObjectList).filter {
            $0.string(kAudioProcessPropertyBundleID)?.lowercased() == bundleID.lowercased()
        }
    }
}
