import ServiceManagement

/// Whether macOS opens Ember when the listener logs in. macOS keeps this, and shows it in
/// System Settings › General › Login Items.
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns what went wrong, in words for the listener.
    static func set(_ isOn: Bool) -> String? {
        do {
            if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            return "macOS didn't allow it. \(error.localizedDescription)"
        }
        guard isOn, SMAppService.mainApp.status == .requiresApproval else { return nil }
        return "Allow Ember in System Settings › General › Login Items."
    }
}
