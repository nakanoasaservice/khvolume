import AppKit

/// One of the keyboard's volume keys going down or up.
struct VolumeKeyEvent: Equatable {
    enum Key: Equatable {
        case up
        case down
        case mute
    }

    let key: Key
    let isDown: Bool
    /// The system sends the key again and again while it is held.
    let isRepeat: Bool
}

extension VolumeKeyEvent {
    /// Reads a volume key from the system-defined event that media keys arrive as; nil for any
    /// other event, and for the other media keys.
    init?(_ event: NSEvent) {
        guard event.type == .systemDefined, Int32(event.subtype.rawValue) == NX_SUBTYPE_AUX_CONTROL_BUTTONS else {
            return nil
        }
        self.init(auxControlButtonData: event.data1)
    }

    /// `data1` of an aux-control-button event: the key in the upper 16 bits, its state in the
    /// next 8 (0x0A down, 0x0B up) and the repeat flag in the lowest bit.
    init?(auxControlButtonData data: Int) {
        switch Int32(truncatingIfNeeded: (data >> 16) & 0xFFFF) {
        case NX_KEYTYPE_SOUND_UP: key = .up
        case NX_KEYTYPE_SOUND_DOWN: key = .down
        case NX_KEYTYPE_MUTE: key = .mute
        default: return nil
        }
        isDown = (data >> 8) & 0xFF == 0x0A
        isRepeat = data & 1 != 0
    }
}
