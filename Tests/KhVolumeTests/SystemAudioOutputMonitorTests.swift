@testable import KhVolume
import Testing

/// Reads this Mac's real devices, so it only checks what holds on any Mac.
@Suite("SystemAudioOutputMonitor")
@MainActor
struct SystemAudioOutputMonitorTests {
    @Test("the Mac's output device is one of the devices that can play sound")
    func currentOutputIsListed() {
        let monitor = SystemAudioOutputMonitor()
        let devices = monitor.outputDevices()

        #expect(devices.allSatisfy { !$0.uid.isEmpty && !$0.name.isEmpty })
        if let output = monitor.currentOutputs().first {
            #expect(devices.contains(output))
        }
    }
}
