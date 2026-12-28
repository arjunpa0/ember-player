/// The device to play on and how.
public struct ResolvedOutput: Hashable, Sendable {
    public let device: OutputDevice
    public let mode: RenderMode
}

/// What the listener chose about outputs. Kept per device, so each one remembers its settings.
public struct OutputPreferences: Hashable, Codable, Sendable {
    /// `nil` follows the Mac's own output.
    public var deviceID: String?
    /// Corrections to our guess of what is a pair of headphones.
    public var isHeadphones: [String: Bool] = [:]
    /// Devices that should get plain stereo instead of their best mode.
    public var plainStereo: Set<String> = []

    public init() {}

    /// A chosen device that isn't connected is skipped, not forgotten: it is used again when it returns.
    public func resolve(connected: [OutputDevice], macOutputID: String?) -> ResolvedOutput? {
        let found = connected.first { $0.id == deviceID } ?? connected.first { $0.id == macOutputID } ?? connected.first
        guard var device = found else { return nil }
        device.isHeadphones = !device.isBuiltInSpeaker && isHeadphones[device.id] ?? device.isHeadphones
        let modes = device.renderModes
        let mode = plainStereo.contains(device.id) ? modes[modes.count - 1] : modes[0]
        return ResolvedOutput(device: device, mode: mode)
    }
}

extension ResolvedOutput {
    /// Headphones going away must not make the music burst out of the speakers.
    public func shouldPause(whenConnectedAre connected: [OutputDevice]) -> Bool {
        device.isHeadphones && !connected.contains { $0.id == device.id }
    }
}
