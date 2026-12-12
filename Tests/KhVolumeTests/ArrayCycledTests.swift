@testable import KhVolume
import Testing

/// How the arrow keys move through the rows of the popover.
@Suite("Array.cycled — the next element, going round")
struct ArrayCycledTests {
    private static let rows = ["mute", "reload", "settings", "quit"]

    @Test(
        "moves one place and goes round at either end",
        arguments: [
            ("mute", 1, "reload"),
            ("settings", -1, "reload"),
            ("quit", 1, "mute"),
            ("mute", -1, "quit"),
        ]
    )
    func step(from current: String, by step: Int, expected: String) {
        #expect(Self.rows.cycled(from: current, by: step) == expected)
    }

    @Test("from nothing, the first going forward and the last going back")
    func fromNothing() {
        #expect(Self.rows.cycled(from: nil, by: 1) == "mute")
        #expect(Self.rows.cycled(from: nil, by: -1) == "quit")
    }

    @Test("from an element that has gone, the same as from nothing")
    func fromGone() {
        #expect(Self.rows.cycled(from: "en15", by: 1) == "mute")
        #expect(Self.rows.cycled(from: "en15", by: -1) == "quit")
    }

    @Test("an empty array has no next element")
    func empty() {
        #expect([String]().cycled(from: "mute", by: 1) == nil)
        #expect([String]().cycled(from: nil, by: -1) == nil)
    }

    @Test("the only element is its own next")
    func single() {
        #expect(["quit"].cycled(from: "quit", by: 1) == "quit")
        #expect(["quit"].cycled(from: "quit", by: -1) == "quit")
    }
}
