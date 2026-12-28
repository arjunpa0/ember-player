import AppKit
@testable import AppleMusic
import Testing

/// These make the messages for Music without sending any.
struct AppleEventTests {
    @Test func `a command has the code from Music's dictionary`() {
        let event = AppleEvent.event("hook", "Next", to: .currentProcess())
        #expect(event.eventClass == AppleEvent.code("hook") && event.eventID == AppleEvent.code("Next"))
        #expect(event.paramDescriptor(forKeyword: keyDirectObject) == nil)
    }

    @Test func `a property of the current track names both`() throws {
        let title = AppleEvent.property("pnam", of: AppleEvent.property("pTrk"))
        #expect(title.descriptorType == typeObjectSpecifier)
        let record = try #require(title.coerce(toDescriptorType: typeAERecord))
        #expect(record.forKeyword(AEKeyword(keyAEKeyData))?.typeCodeValue == AppleEvent.code("pnam"))
        #expect(record.forKeyword(AEKeyword(keyAEContainer))?.descriptorType == typeObjectSpecifier)
    }

    @Test func `the first picture is asked for by number`() throws {
        let picture = AppleEvent.first("cArt", of: AppleEvent.property("pTrk"))
        let record = try #require(picture.coerce(toDescriptorType: typeAERecord))
        #expect(record.forKeyword(AEKeyword(keyAEDesiredClass))?.typeCodeValue == AppleEvent.code("cArt"))
        #expect(record.forKeyword(AEKeyword(keyAEKeyData))?.int32Value == 1)
    }

    @Test func `missing values and empty names count as nothing`() {
        #expect(NSAppleEventDescriptor(typeCode: AppleEvent.code("msng")).seconds == nil)
        #expect(NSAppleEventDescriptor(double: 12.5).seconds == 12.5)
        #expect(NSAppleEventDescriptor(string: "").text == nil)
    }
}
