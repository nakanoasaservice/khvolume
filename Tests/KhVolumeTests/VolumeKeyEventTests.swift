import AppKit
@testable import KhVolume
import Testing

@Suite("VolumeKeyEvent — reading media key events")
@MainActor
struct VolumeKeyEventTests {
    /// `data1` as the system builds it: key code, then state, then the repeat flag.
    private static func data(key: Int, state: Int, isRepeat: Bool = false) -> Int {
        key << 16 | state << 8 | (isRepeat ? 1 : 0)
    }

    private static func systemDefinedEvent(subtype: Int16, data1: Int) throws -> NSEvent {
        try #require(NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: subtype,
            data1: data1,
            data2: -1
        ))
    }

    @Test("the three volume keys are told apart", arguments: [
        (0, VolumeKeyEvent.Key.up),
        (1, VolumeKeyEvent.Key.down),
        (7, VolumeKeyEvent.Key.mute),
    ] as [(Int, VolumeKeyEvent.Key)])
    func keys(code: Int, expected: VolumeKeyEvent.Key) {
        let event = VolumeKeyEvent(auxControlButtonData: Self.data(key: code, state: 0x0A))
        #expect(event == VolumeKeyEvent(key: expected, isDown: true, isRepeat: false))
    }

    @Test("a release and a repeat are told from a press")
    func stateAndRepeat() {
        let release = VolumeKeyEvent(auxControlButtonData: Self.data(key: 0, state: 0x0B))
        let held = VolumeKeyEvent(auxControlButtonData: Self.data(key: 0, state: 0x0A, isRepeat: true))

        #expect(release == VolumeKeyEvent(key: .up, isDown: false, isRepeat: false))
        #expect(held == VolumeKeyEvent(key: .up, isDown: true, isRepeat: true))
    }

    /// Play, brightness and the other media keys stay the system's.
    @Test("other media keys are not volume keys", arguments: [2, 3, 16, 20])
    func otherMediaKeys(code: Int) {
        #expect(VolumeKeyEvent(auxControlButtonData: Self.data(key: code, state: 0x0A)) == nil)
    }

    @Test("a media key event from the system is read")
    func mediaKeyEvent() throws {
        let event = try Self.systemDefinedEvent(subtype: 8, data1: Self.data(key: 1, state: 0x0A))
        #expect(VolumeKeyEvent(event) == VolumeKeyEvent(key: .down, isDown: true, isRepeat: false))
    }

    /// System-defined events also carry other things, such as mouse buttons (subtype 7).
    @Test("a system-defined event of another kind is not a volume key")
    func otherSubtype() throws {
        let event = try Self.systemDefinedEvent(subtype: 7, data1: Self.data(key: 1, state: 0x0A))
        #expect(VolumeKeyEvent(event) == nil)
    }
}
