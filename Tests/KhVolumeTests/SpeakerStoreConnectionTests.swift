import Foundation
@testable import KhVolume
import Testing

@Suite("SpeakerStore — Connection", .serialized)
@MainActor
struct SpeakerStoreConnectionTests {
    private let offline = SpeakerError.unreachable(speaker: "Left")

    private func configured(_ interface: String? = "en15") -> AppConfig {
        var config = AppConfig()
        config.networkInterface = interface
        return config
    }

    // MARK: startup

    @Test("start watches the network and reads the speakers")
    func startup() async {
        let speakers = MockSpeakerGroup()
        speakers.outputs = [.stub(level: 62)]
        let monitor = MockNetworkInterfaceMonitor()
        let store = SpeakerStore(
            config: configured(),
            speakers: speakers,
            listInterfaces: { [NetworkInterface(name: "en15", label: "USB LAN", isActive: true)] },
            defaults: .makeForTesting(),
            networkMonitor: monitor,
            networkRecoveryDelay: .zero
        )

        store.start()
        #expect(store.connection == .searching)
        await store.settle()

        #expect(monitor.startCallCount == 1)
        #expect(store.interfaces.map(\.name) == ["en15"])
        #expect(speakers.connectCalls.map(\.interface) == ["en15"])
        #expect(speakers.connectCalls.map(\.rescan) == [false])
        #expect(store.connection == .connected)
        #expect(store.level == 62)
    }

    // MARK: refresh

    @Test("refresh shows what the speakers report")
    func refreshSuccess() async {
        let speakers = MockSpeakerGroup()
        speakers.outputs = [.stub(level: 80)]
        let store = SpeakerStore.makeForTesting(speakers: speakers)

        store.refresh()
        #expect(store.connection == .connected)  // re-reading does not block the controls
        await store.settle()

        #expect(store.level == 80)
        #expect(store.connection == .connected)
    }

    @Test("a failed refresh marks the connection failed and forgets the outputs")
    func refreshFailure() async {
        let speakers = MockSpeakerGroup()
        speakers.connectError = offline
        let store = SpeakerStore.makeForTesting(speakers: speakers)

        store.refresh()
        await store.settle()

        #expect(store.connection == .failed(offline))
        #expect(store.outputs.isEmpty)
    }

    @Test("refreshes asked for while one is waiting are one read")
    func refreshIsCoalesced() async {
        let speakers = MockSpeakerGroup()
        let store = SpeakerStore.makeForTesting(speakers: speakers)

        store.refresh()
        store.refresh()
        store.preparePopover()
        await store.settle()

        #expect(speakers.connectCalls.count == 1)
    }

    @Test("a retry after a failure keeps showing the failure until it succeeds")
    func retryAfterFailure() async {
        let speakers = MockSpeakerGroup()
        let store = SpeakerStore.makeForTesting(speakers: speakers)
        store.connection = .failed(offline)

        store.refresh()
        #expect(store.connection == .failed(offline))
        await store.settle()

        #expect(store.connection == .connected)
    }

    @Test("a missing interface is reported as a failure")
    func noInterface() async {
        let speakers = MockSpeakerGroup()
        speakers.connectError = .noInterface
        let store = SpeakerStore.makeForTesting(config: configured(nil), speakers: speakers)

        store.refresh()
        await store.settle()

        #expect(speakers.connectCalls.map(\.interface) == [nil])
        #expect(store.errorMessage == "No network interface selected")
    }

    // MARK: selectInterface

    @Test("selectInterface saves the interface and searches for speakers on it")
    func selectInterface() async {
        let speakers = MockSpeakerGroup()
        speakers.outputs = [.stub(level: 44)]
        let defaults = UserDefaults.makeForTesting()
        let store = SpeakerStore.makeForTesting(config: configured("en0"), speakers: speakers, defaults: defaults)

        await store.selectInterface("en15")

        #expect(store.config.networkInterface == "en15")
        #expect(AppDefaults.loadConfig(from: defaults).networkInterface == "en15")
        #expect(speakers.connectCalls.map(\.interface) == ["en15"])
        #expect(speakers.connectCalls.map(\.rescan) == [true])
        #expect(store.connection == .connected)
        #expect(store.level == 44)
    }

    @Test("selectInterface reports when no speakers are found")
    func selectInterfaceFindsNothing() async {
        let speakers = MockSpeakerGroup()
        speakers.connectError = .noSpeakersFound(interface: "en15")
        let store = SpeakerStore.makeForTesting(speakers: speakers)

        await store.selectInterface("en15")

        #expect(store.connection == .failed(.noSpeakersFound(interface: "en15")))
    }

    @Test("selectInterface is ignored while searching")
    func selectInterfaceWhileSearching() async {
        let speakers = MockSpeakerGroup()
        let store = SpeakerStore.makeForTesting(config: configured("en0"), speakers: speakers)
        store.connection = .searching

        await store.selectInterface("en15")

        #expect(store.config.networkInterface == "en0")
        #expect(speakers.connectCalls.isEmpty)
    }

    // MARK: reload

    @Test("reload lists the interfaces again and searches the selected one for speakers")
    func reload() async {
        let speakers = MockSpeakerGroup()
        speakers.outputs = [.stub(level: 44)]
        var interfaces: [NetworkInterface] = []
        let store = SpeakerStore.makeForTesting(
            config: configured("en15"), speakers: speakers
        ) { interfaces }
        interfaces = [NetworkInterface(name: "en15", label: "USB LAN", isActive: true)]

        await store.reload()

        #expect(store.interfaces.map(\.name) == ["en15"])
        #expect(store.config.networkInterface == "en15")
        #expect(speakers.connectCalls.map(\.interface) == ["en15"])
        #expect(speakers.connectCalls.map(\.rescan) == [true])
        #expect(store.connection == .connected)
        #expect(store.level == 44)
    }

    @Test("reload is ignored while searching")
    func reloadWhileSearching() async {
        let speakers = MockSpeakerGroup()
        let store = SpeakerStore.makeForTesting(speakers: speakers)
        store.connection = .searching

        await store.reload()

        #expect(speakers.connectCalls.isEmpty)
    }

    // MARK: network changes

    private let lan = [NetworkInterface(name: "en15", label: "USB LAN", isActive: true)]

    private func startedStore(
        speakers: MockSpeakerGroup,
        monitor: MockNetworkInterfaceMonitor,
        recoveryDelay: Duration = .zero,
        interfaces: @escaping () -> [NetworkInterface]
    ) async -> SpeakerStore {
        let store = SpeakerStore(
            config: configured(),
            speakers: speakers,
            listInterfaces: interfaces,
            defaults: .makeForTesting(),
            networkMonitor: monitor,
            networkRecoveryDelay: recoveryDelay
        )
        store.start()
        await store.settle()
        return store
    }

    /// Lets the tasks a change of a port starts (disconnect, reconnect after the wait) run.
    private func drainNetworkTasks(_ store: SpeakerStore) async {
        for _ in 0..<50 { await Task.yield() }
        await store.settle()
    }

    @Test("the speakers' port losing link drops the connections")
    func linkLostDisconnects() async {
        let speakers = MockSpeakerGroup()
        let monitor = MockNetworkInterfaceMonitor()
        let store = await startedStore(speakers: speakers, monitor: monitor) { lan }

        monitor.simulateChange(of: "en15", hasLink: false)
        await drainNetworkTasks(store)

        #expect(speakers.disconnectCallCount == 1)
        #expect(speakers.connectCalls.count == 1)  // only the startup read
    }

    @Test("link back on the speakers' port reconnects when the connection had failed")
    func linkBackReconnects() async {
        let speakers = MockSpeakerGroup()
        speakers.connectError = offline
        let monitor = MockNetworkInterfaceMonitor()
        let store = await startedStore(speakers: speakers, monitor: monitor) { lan }
        #expect(store.connection == .failed(offline))

        speakers.connectError = nil
        monitor.simulateChange(of: "en15", hasLink: true)
        await drainNetworkTasks(store)

        #expect(store.connection == .connected)
    }

    @Test("link back on the speakers' port leaves a working connection alone")
    func linkBackWhileConnected() async {
        let speakers = MockSpeakerGroup()
        let monitor = MockNetworkInterfaceMonitor()
        let store = await startedStore(speakers: speakers, monitor: monitor) { lan }

        monitor.simulateChange(of: "en15", hasLink: true)
        await drainNetworkTasks(store)

        #expect(speakers.connectCalls.count == 1)
    }

    @Test("link lost again before the wait is over does not reconnect")
    func linkLostDuringTheWait() async throws {
        let speakers = MockSpeakerGroup()
        speakers.connectError = offline
        let monitor = MockNetworkInterfaceMonitor()
        let store = await startedStore(
            speakers: speakers, monitor: monitor, recoveryDelay: .milliseconds(50)
        ) { lan }

        monitor.simulateChange(of: "en15", hasLink: true)
        monitor.simulateChange(of: "en15", hasLink: false)
        try await Task.sleep(for: .milliseconds(300))
        await drainNetworkTasks(store)

        #expect(speakers.connectCalls.count == 1)
        #expect(store.connection == .failed(offline))
    }

    /// Wi-Fi comes and goes without the speakers noticing, when they are on a port of their own.
    @Test("a change of another port touches no connection, and lists the ports again")
    func otherPort() async {
        let speakers = MockSpeakerGroup()
        speakers.connectError = offline
        let monitor = MockNetworkInterfaceMonitor()
        var ports = lan
        let store = await startedStore(speakers: speakers, monitor: monitor) { ports }

        ports.append(NetworkInterface(name: "en0", label: "Wi-Fi", isActive: true))
        monitor.simulateChange(of: "en0", hasLink: true)
        await drainNetworkTasks(store)

        #expect(speakers.disconnectCallCount == 0)
        #expect(speakers.connectCalls.count == 1)
        #expect(store.interfaces.map(\.name) == ["en15", "en0"])
    }
}
