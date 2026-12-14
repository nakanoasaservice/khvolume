@testable import KhVolume

@MainActor
final class MockNetworkInterfaceMonitor: NetworkInterfaceMonitor {
    var onChange: (@MainActor (String, Bool) -> Void)?

    private(set) var startCallCount = 0

    func start() {
        startCallCount += 1
    }

    /// Reports a change of a port, as the system would.
    func simulateChange(of interface: String, hasLink: Bool) {
        onChange?(interface, hasLink)
    }
}
