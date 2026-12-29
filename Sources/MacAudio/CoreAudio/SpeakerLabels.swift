import AudioToolbox
import SurroundCore

extension Speaker {
    /// `nil` for channels that aren't one of our speakers.
    init?(label: AudioChannelLabel) {
        switch label {
        case kAudioChannelLabel_Left: self = .left
        case kAudioChannelLabel_Right: self = .right
        case kAudioChannelLabel_Center, kAudioChannelLabel_Mono: self = .center
        case kAudioChannelLabel_LFEScreen: self = .subwoofer
        case kAudioChannelLabel_LeftSurround, kAudioChannelLabel_LeftSurroundDirect: self = .surroundLeft
        case kAudioChannelLabel_RightSurround, kAudioChannelLabel_RightSurroundDirect: self = .surroundRight
        case kAudioChannelLabel_RearSurroundLeft: self = .rearLeft
        case kAudioChannelLabel_RearSurroundRight: self = .rearRight
        default: return nil
        }
    }
}

extension Speaker {
    var label: AudioChannelLabel {
        switch self {
        case .left: kAudioChannelLabel_Left
        case .right: kAudioChannelLabel_Right
        case .center: kAudioChannelLabel_Center
        case .subwoofer: kAudioChannelLabel_LFEScreen
        case .surroundLeft: kAudioChannelLabel_LeftSurround
        case .surroundRight: kAudioChannelLabel_RightSurround
        case .rearLeft: kAudioChannelLabel_RearSurroundLeft
        case .rearRight: kAudioChannelLabel_RearSurroundRight
        }
    }
}

/// The speaker for each channel of a Core Audio layout, in channel order.
///
/// 5.1 whose surrounds are labelled "rear" is ordinary 5.1, so they become surrounds.
func speakers(in layout: UnsafePointer<AudioChannelLayout>) -> [Speaker?] {
    var found = channelLabels(in: layout).map(Speaker.init(label:))
    if !found.contains(.surroundLeft), !found.contains(.surroundRight) {
        found = found.map { $0 == .rearLeft ? .surroundLeft : $0 == .rearRight ? .surroundRight : $0 }
    }
    return found
}

func channelLabels(in layout: UnsafePointer<AudioChannelLayout>) -> [AudioChannelLabel] {
    switch layout.pointee.mChannelLayoutTag {
    case kAudioChannelLayoutTag_UseChannelDescriptions:
        return describedLabels(in: layout)
    case kAudioChannelLayoutTag_UseChannelBitmap:
        return expand(kAudioFormatProperty_ChannelLayoutForBitmap, layout.pointee.mChannelBitmap.rawValue)
    case let tag:
        return expand(kAudioFormatProperty_ChannelLayoutForTag, tag)
    }
}

private func describedLabels(in layout: UnsafePointer<AudioChannelLayout>) -> [AudioChannelLabel] {
    let first = UnsafeRawPointer(layout) + MemoryLayout<AudioChannelLayout>.offset(of: \.mChannelDescriptions)!
    let list = first.assumingMemoryBound(to: AudioChannelDescription.self)
    return (0..<Int(layout.pointee.mNumberChannelDescriptions)).map { list[$0].mChannelLabel }
}

private func expand(_ property: AudioFormatPropertyID, _ value: UInt32) -> [AudioChannelLabel] {
    var value = value, size: UInt32 = 0
    guard AudioFormatGetPropertyInfo(property, 4, &value, &size) == noErr, size > 0 else { return [] }
    let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: 8)
    defer { raw.deallocate() }
    guard AudioFormatGetProperty(property, 4, &value, &size, raw) == noErr else { return [] }
    // macOS fills in the descriptions but leaves the original tag on the layout.
    return describedLabels(in: raw.assumingMemoryBound(to: AudioChannelLayout.self))
}
