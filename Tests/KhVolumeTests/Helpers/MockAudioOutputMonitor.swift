@testable import KhVolume

@MainActor
final class MockAudioOutputMonitor: AudioOutputMonitor {
    var onChange: (@MainActor () -> Void)?

    /// Every device that can play sound.
    var devices: [AudioOutputDevice] = []
    /// The devices sound goes to.
    var current: [AudioOutputDevice] = []
    private(set) var startCallCount = 0

    func start() {
        startCallCount += 1
    }

    func outputDevices() -> [AudioOutputDevice] {
        devices
    }

    func currentOutputs() -> [AudioOutputDevice] {
        current
    }

    /// Simulate the Mac switching its sound output in tests.
    func simulateOutputChange(to current: [AudioOutputDevice]) {
        self.current = current
        onChange?()
    }
}
