@testable import KhVolume
import Testing

@Suite("SystemNetworkInterfaceMonitor")
@MainActor
struct SystemNetworkInterfaceMonitorTests {
    /// The store closes the speakers' connections on a change, so a report of how things are at
    /// the start would close the ones it had just opened.
    @Test("starting reports nothing by itself")
    func startIsNotAChange() async throws {
        let monitor = SystemNetworkInterfaceMonitor()
        var changes = 0
        monitor.onChange = { _, _ in changes += 1 }

        monitor.start()
        try await Task.sleep(for: .milliseconds(500))
        monitor.stop()

        #expect(changes == 0)
    }

    @Test("the changed keys name their ports, each one once")
    func interfacesInKeys() {
        let keys = [
            "State:/Network/Interface/en15/Link",
            "State:/Network/Interface/en15/IPv6",
            "State:/Network/Interface/en0/Link",
        ]

        #expect(SystemNetworkInterfaceMonitor.interfaces(in: keys) == ["en15", "en0"])
    }

    @Test("a key that is not about a port names none", arguments: [
        "State:/Network/Interface",
        "State:/Network/Global/IPv6",
        "State:/Network/Service/1234/IPv6",
        "",
    ])
    func otherKeys(key: String) {
        #expect(SystemNetworkInterfaceMonitor.interfaces(in: [key]).isEmpty)
    }
}
