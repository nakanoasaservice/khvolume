@testable import KhVolume

@MainActor
final class MockVolumeKeyTap: VolumeKeyTap {
    var onKey: (@MainActor (VolumeKeyEvent) -> Void)?

    /// Whether the system lets the tap be installed.
    var isAllowed = true
    private(set) var isInstalled = false

    func install() -> Bool {
        isInstalled = isAllowed
        return isInstalled
    }

    func remove() {
        isInstalled = false
    }

    /// Simulate a key press in tests; like the real tap, it reports nothing unless installed.
    func simulateKey(_ event: VolumeKeyEvent) {
        if isInstalled { onKey?(event) }
    }
}
