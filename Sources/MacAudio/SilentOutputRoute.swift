import AudioToolbox
import Foundation
import SurroundCore

/// Lets the Music app play to a silent output, so that it sends its surround mix.
///
/// Music only sends 5.1 to an output that has 5.1 speakers. The "Ember" output (see
/// `Driver/`) is a silent device with a channel for every speaker; BlackHole, which it is made from,
/// works too. While it is the Mac's output, this app takes the channels from it and plays them on
/// the listener's real output, which is given back to the Mac afterwards.
@MainActor
public final class SilentOutputRoute {
    /// The best one first. "SurroundPlayer" is what the Ember output was called before.
    private static let loopbackIDs = ["Ember_UID", "SurroundPlayer_UID", "BlackHole16ch_UID"]
    private static let savedKey = "borrowedOutput"

    private var loan = BorrowedOutput(loopbackIDs: Set(loopbackIDs)) {
        // Remembered on disk, so a crash can't leave the Mac silent for good.
        didSet { UserDefaults.standard.set(loan.originalID, forKey: Self.savedKey) }
    }
    private var lastOutputID: String?
    private var followed: (device: String, volume: Float, isMuted: Bool)?

    public init() {
        if let original = UserDefaults.standard.string(forKey: Self.savedKey) {
            loan = BorrowedOutput(loopbackIDs: Set(Self.loopbackIDs), originalID: original)
            end()
        }
    }

    public var isActive: Bool { loan.originalID != nil }

    /// Whether this is the loopback device, which nobody hears.
    public func isLoopback(_ device: OutputDevice) -> Bool { Self.loopbackIDs.contains(device.id) }

    /// The loopback device, if it is installed.
    private var device: OutputDevice? {
        let connected = DeviceList.connected()
        return Self.loopbackIDs.lazy.compactMap { id in connected.first { $0.id == id } }.first
    }
    private var objectID: AudioObjectID? { Self.loopbackIDs.lazy.compactMap(DeviceList.objectID).first }

    /// Sets the loopback device up as 5.1 speakers. `nil` if that isn't possible.
    public func prepare() -> OutputDevice? {
        guard let id = objectID else { return nil }
        if device?.speakerLayout.hasSurrounds != true { id.setSpeakers(.surround51) }
        return device.flatMap { $0.speakerLayout.hasSurrounds ? $0 : nil }
    }

    /// Starts playing the Mac's sound into the loopback device. Returns whether it worked.
    public func begin() -> Bool {
        let current = DeviceList.macOutputID()
        guard let id = objectID else { return false }
        loan.borrow(from: current)
        if AudioObjectID.system.setValue(id, kAudioHardwarePropertyDefaultOutputDevice) { return true }
        loan = BorrowedOutput(loopbackIDs: Set(Self.loopbackIDs))
        return false
    }

    public func end() {
        followed = nil
        guard isActive else { return }
        let connected = DeviceList.connected()
        guard let target = loan.giveBack(connected: connected, macSays: DeviceList.macOutputID()) else { return }
        // By way of the built-in speakers: macOS returns to the output before last when headphones
        // disconnect, and that must not be the loopback, which nobody hears.
        if let fallback = loan.fallback(connected: connected), fallback != target { Self.setMacOutput(fallback) }
        Self.setMacOutput(target)
        lastOutputID = target
    }

    @discardableResult private static func setMacOutput(_ deviceID: String) -> Bool {
        DeviceList.objectID(of: deviceID).map { AudioObjectID.system.setValue($0, kAudioHardwarePropertyDefaultOutputDevice) } ?? false
    }

    /// The Mac's real output. If something else became the output, it takes the loopback back.
    public func macOutputID() -> String? {
        let current = DeviceList.macOutputID()
        guard isActive else {
            defer { lastOutputID = DeviceList.macOutputID() }
            guard let better = loan.rescue(connected: DeviceList.connected(), macSays: current, before: lastOutputID) else { return current }
            Self.setMacOutput(better)
            return better
        }
        let real = loan.output(macSays: current)
        if let id = objectID, current != id.string(kAudioDevicePropertyDeviceUID) {
            _ = AudioObjectID.system.setValue(id, kAudioHardwarePropertyDefaultOutputDevice)
        }
        return real
    }

    /// The volume keys now turn the loopback device up and down; this passes that on to the
    /// device that is heard. Call it regularly.
    public func passOnVolume(to deviceID: String) {
        guard isActive, let loopback = objectID,
              let device = DeviceList.objectID(of: deviceID) else { return }
        guard let followed, followed.device == deviceID else {
            // Start from where the listener had it.
            let volume = device.volume ?? 1, isMuted = device.isMuted
            loopback.setVolume(volume)
            loopback.setMuted(isMuted)
            self.followed = (deviceID, loopback.volume ?? volume, loopback.isMuted)
            return
        }
        let volume = loopback.volume ?? followed.volume, isMuted = loopback.isMuted
        if abs(volume - followed.volume) > 0.001 { device.setVolume(volume) }
        if isMuted != followed.isMuted { device.setMuted(isMuted) }
        self.followed = (deviceID, volume, isMuted)
    }
}
