/// Keeps track of the Mac's real output while it is set to a loopback device, which nobody hears,
/// so that an app's surround sound can be captured from there.
public struct BorrowedOutput: Hashable, Sendable {
    /// Every loopback device this app knows.
    public let loopbackIDs: Set<String>
    /// The device to give back; `nil` when nothing is borrowed.
    public private(set) var originalID: String?

    public init(loopbackIDs: Set<String>, originalID: String? = nil) {
        self.loopbackIDs = loopbackIDs
        self.originalID = originalID
    }

    public mutating func borrow(from current: String?) {
        if let current, !loopbackIDs.contains(current) { originalID = current }
    }

    /// The output the listener means, whatever macOS says now. Someone picking another output, or
    /// macOS switching to headphones that just connected, changes what will be given back.
    public mutating func output(macSays current: String?) -> String? {
        guard originalID != nil else { return current }
        if let current, !loopbackIDs.contains(current) { originalID = current }
        return originalID
    }

    /// Ends the loan. Returns the device macOS should use, or `nil` to leave it alone.
    public mutating func giveBack(connected: [OutputDevice], macSays current: String?) -> String? {
        defer { originalID = nil }
        guard let originalID, let current, loopbackIDs.contains(current) else { return nil }
        return connected.contains { $0.id == originalID } ? originalID : fallback(connected: connected)
    }

    /// A device that is always there and can be heard.
    public func fallback(connected: [OutputDevice]) -> String? {
        let real = connected.filter { !loopbackIDs.contains($0.id) }
        return (real.first { $0.id == "BuiltInSpeakerDevice" } ?? real.first)?.id
    }

    /// When headphones disconnect, macOS returns to the output used before them, which can be the
    /// loopback. Nobody chose that, so this returns what to use instead.
    public func rescue(connected: [OutputDevice], macSays current: String?, before: String?) -> String? {
        guard originalID == nil, let current, loopbackIDs.contains(current), let before, !loopbackIDs.contains(before),
              !connected.contains(where: { $0.id == before }) else { return nil }
        return fallback(connected: connected)
    }
}
