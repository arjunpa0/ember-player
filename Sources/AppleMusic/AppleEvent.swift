import AppKit

/// One question or command for another app, in the language macOS apps use between them.
/// The four-letter codes are from Music's own scripting dictionary (open it in Script Editor).
struct AppleEvent {
    let app: NSAppleEventDescriptor

    /// The running app only, so that asking never opens it.
    init?(bundleID: String) {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else { return nil }
        self.app = NSAppleEventDescriptor(processIdentifier: app.processIdentifier)
    }

    /// macOS asks the listener for permission the first time, and this waits for the answer.
    var isAllowed: Bool {
        AEDeterminePermissionToAutomateTarget(app.aeDesc, typeWildCard, typeWildCard, true) != OSStatus(errAEEventNotPermitted)
    }

    func get(_ object: NSAppleEventDescriptor) -> NSAppleEventDescriptor? { send("core", "getd", about: object) }

    func set(_ object: NSAppleEventDescriptor, to value: NSAppleEventDescriptor) {
        _ = send("core", "setd", about: object, value: value)
    }

    func command(_ suite: String, _ name: String) { _ = send(suite, name) }

    private func send(_ suite: String, _ name: String, about object: NSAppleEventDescriptor? = nil,
                      value: NSAppleEventDescriptor? = nil) -> NSAppleEventDescriptor? {
        let event = Self.event(suite, name, to: app, about: object, value: value)
        return try? event.sendEvent(options: [.waitForReply, .neverInteract], timeout: 2).paramDescriptor(forKeyword: keyDirectObject)
    }

    static func event(_ suite: String, _ name: String, to app: NSAppleEventDescriptor,
                      about object: NSAppleEventDescriptor? = nil, value: NSAppleEventDescriptor? = nil) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(eventClass: code(suite), eventID: code(name), targetDescriptor: app,
                                           returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        if let object { event.setParam(object, forKeyword: keyDirectObject) }
        if let value { event.setParam(value, forKeyword: keyAEData) }
        return event
    }

    // MARK: Naming things in the app

    static func property(_ name: String, of owner: NSAppleEventDescriptor = .null()) -> NSAppleEventDescriptor {
        object(kind: "prop", form: "prop", NSAppleEventDescriptor(typeCode: code(name)), of: owner)
    }

    /// The first of several things, such as a song's first picture.
    static func first(_ kind: String, of owner: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        object(kind: kind, form: "indx", NSAppleEventDescriptor(int32: 1), of: owner)
    }

    private static func object(kind: String, form: String, _ which: NSAppleEventDescriptor,
                               of owner: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        let object = NSAppleEventDescriptor.record()
        object.setDescriptor(NSAppleEventDescriptor(typeCode: code(kind)), forKeyword: AEKeyword(keyAEDesiredClass))
        object.setDescriptor(NSAppleEventDescriptor(enumCode: code(form)), forKeyword: AEKeyword(keyAEKeyForm))
        object.setDescriptor(which, forKeyword: AEKeyword(keyAEKeyData))
        object.setDescriptor(owner, forKeyword: AEKeyword(keyAEContainer))
        return object.coerce(toDescriptorType: typeObjectSpecifier) ?? object
    }

    static func code(_ text: String) -> FourCharCode { text.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }
}

extension NSAppleEventDescriptor {
    /// `nil` for Music's "missing value".
    var seconds: Double? { coerce(toDescriptorType: typeIEEE64BitFloatingPoint)?.doubleValue }
    var text: String? { stringValue.flatMap { $0.isEmpty ? nil : $0 } }
}
