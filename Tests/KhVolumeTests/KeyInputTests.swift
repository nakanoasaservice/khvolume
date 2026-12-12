@testable import KhVolume
import Testing

/// These tests wait in real time: the hold and repeat delays are what is being tested.
@Suite("KeyInput — a shortcut tapped and held")
@MainActor
struct KeyInputShortcutTests {
    private func makeKeys(showHUD: @escaping () -> Void) -> (KeyInput, SpeakerStore) {
        let store = SpeakerStore.makeForTesting(outputs: [.stub(level: 50)])
        let keys = KeyInput(
            store: store, holdThreshold: .milliseconds(40), repeatInterval: .milliseconds(5), showHUD: showHUD
        )
        return (keys, store)
    }

    @Test("a tap is one step")
    func tap() async throws {
        var steps = 0
        let (keys, store) = makeKeys { steps += 1 }

        keys.shortcutDown(.down)
        keys.shortcutUp(.down)
        try await Task.sleep(for: .milliseconds(100))

        #expect(steps == 1)
        #expect(store.level == 49)
    }

    @Test("a keyboard volume key press is one step, with nothing left running")
    func volumeKeyLeavesNothingRunning() async throws {
        var steps = 0
        let (keys, store) = makeKeys { steps += 1 }

        keys.volumeKey(VolumeKeyEvent(key: .up, isDown: true, isRepeat: false))
        try await Task.sleep(for: .milliseconds(100))

        #expect(steps == 1)
        #expect(store.level == 51)
    }

    @Test("holding repeats the step, and releasing stops it")
    func holdRepeatsUntilRelease() async throws {
        var steps = 0
        let (keys, store) = makeKeys { steps += 1 }

        keys.shortcutDown(.up)
        #expect(steps == 1)
        try await Task.sleep(for: .milliseconds(200))
        keys.shortcutUp(.up)

        let stepsWhileHeld = steps
        #expect(stepsWhileHeld > 1)
        try await Task.sleep(for: .milliseconds(100))
        #expect(steps == stepsWhileHeld)
        #expect(store.level == 50 + Double(stepsWhileHeld))
    }
}

@Suite("KeyInput — the keyboard's volume keys")
@MainActor
struct KeyInputVolumeKeyTests {
    private final class HUD {
        var showCount = 0
    }

    /// Speakers at level 50, not muted.
    @MainActor
    private struct Fixture {
        let speakers = MockSpeakerGroup()
        let hud = HUD()
        let store: SpeakerStore
        let keys: KeyInput

        init() {
            store = .makeForTesting(speakers: speakers, outputs: [.stub(level: 50)])
            keys = KeyInput(store: store) { [hud] in hud.showCount += 1 }
        }

        /// Lets the task that a mute key starts run to its end. It, the store and the mock
        /// speakers are all on the main actor, so yielding is all it takes.
        func settle() async {
            for _ in 0..<100 { await Task.yield() }
        }
    }

    private static func down(_ key: VolumeKeyEvent.Key, isRepeat: Bool = false) -> VolumeKeyEvent {
        VolumeKeyEvent(key: key, isDown: true, isRepeat: isRepeat)
    }

    @Test("a press is one step", arguments: [(VolumeKeyEvent.Key.up, 51.0), (.down, 49.0)])
    func press(key: VolumeKeyEvent.Key, expected: Double) {
        let fixture = Fixture()

        fixture.keys.volumeKey(Self.down(key))

        #expect(fixture.store.level == expected)
        #expect(fixture.hud.showCount == 1)
    }

    @Test("every repeat the system sends while a key is held is another step")
    func heldKeySteps() {
        let fixture = Fixture()

        fixture.keys.volumeKey(Self.down(.up))
        fixture.keys.volumeKey(Self.down(.up, isRepeat: true))
        fixture.keys.volumeKey(Self.down(.up, isRepeat: true))

        #expect(fixture.store.level == 53)
        #expect(fixture.hud.showCount == 3)
    }

    @Test("a key going up does nothing", arguments: [VolumeKeyEvent.Key.up, .down, .mute])
    func release(key: VolumeKeyEvent.Key) async {
        let fixture = Fixture()

        fixture.keys.volumeKey(VolumeKeyEvent(key: key, isDown: false, isRepeat: false))
        await fixture.settle()

        #expect(fixture.store.level == 50)
        #expect(fixture.speakers.setMutedArgs.isEmpty)
        #expect(fixture.hud.showCount == 0)
    }

    @Test("the mute key mutes and shows the HUD")
    func mute() async {
        let fixture = Fixture()

        fixture.keys.volumeKey(Self.down(.mute))
        await fixture.settle()

        #expect(fixture.store.isMuted)
        #expect(fixture.speakers.setMutedArgs == [true])
        #expect(fixture.hud.showCount == 1)
    }

    @Test("holding the mute key mutes once")
    func heldMuteKey() async {
        let fixture = Fixture()

        fixture.keys.volumeKey(Self.down(.mute))
        fixture.keys.volumeKey(Self.down(.mute, isRepeat: true))
        fixture.keys.volumeKey(Self.down(.mute, isRepeat: true))
        await fixture.settle()

        #expect(fixture.speakers.setMutedArgs == [true])
        #expect(fixture.hud.showCount == 1)
    }
}
