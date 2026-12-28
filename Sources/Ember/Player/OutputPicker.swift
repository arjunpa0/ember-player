import Observation
import SurroundCore

/// Knows the connected outputs, and which one the listener wants and how.
@Observable
final class OutputPicker {
    private(set) var devices: [OutputDevice] = []
    /// Where sound goes now. `nil` when nothing is connected.
    private(set) var output: ResolvedOutput?
    private(set) var macOutputID: String?
    private var preferences: OutputPreferences { didSet { settings.outputs = preferences } }

    /// The output is another one now, or the same one in another way.
    @ObservationIgnored var onChange: () -> Void = {}
    /// The headphones that were in use are gone. Called before anything moves to another output.
    @ObservationIgnored var onHeadphonesLost: (OutputDevice) -> Void = { _ in }

    private let settings: Settings
    private let sound: any SoundDevices
    private let route: any SurroundRoute

    init(_ services: Services, settings: Settings) {
        self.settings = settings
        sound = services.devices
        route = services.route
        preferences = settings.outputs
        refresh()
    }

    /// Looks again at what is connected.
    func refresh() {
        devices = sound.connected()
        macOutputID = route.macOutputID()
        if let output, output.shouldPause(whenConnectedAre: devices) { onHeadphonesLost(output.device) }
        apply()
    }

    private func apply() {
        let resolved = preferences.resolve(connected: devices, macOutputID: macOutputID)
        guard resolved != output else { return }
        output = resolved
        onChange()
    }

    /// `nil` follows the Mac's own output.
    var chosenID: String? {
        get { preferences.deviceID }
        set { preferences.deviceID = newValue; apply() }
    }

    /// The devices worth offering. Playing to the loopback would be silent.
    var audibleDevices: [OutputDevice] { devices.filter { !route.isLoopback($0) || $0.id == chosenID } }
    var macOutputName: String? { devices.first { $0.id == macOutputID }?.name }
    var isChosenMissing: Bool { chosenID.map { id in !devices.contains { $0.id == id } } ?? false }
    var hasLoopback: Bool { devices.contains(where: route.isLoopback) }
    var isLoopback: Bool { output.map { route.isLoopback($0.device) } ?? false }

    var isPlainStereo: Bool {
        get { output.map { preferences.plainStereo.contains($0.device.id) } ?? false }
        set {
            guard let id = output?.device.id else { return }
            if newValue { preferences.plainStereo.insert(id) } else { preferences.plainStereo.remove(id) }
            apply()
        }
    }

    var isHeadphones: Bool {
        get { output?.device.isHeadphones ?? false }
        set {
            guard let id = output?.device.id else { return }
            preferences.isHeadphones[id] = newValue
            apply()
        }
    }
}
