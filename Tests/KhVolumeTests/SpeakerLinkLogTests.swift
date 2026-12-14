import Foundation
@testable import KhVolume
import OSLog
import Testing

@Suite("SpeakerLink — what it logs")
struct SpeakerLinkLogTests {
    /// What the app wrote to the system log about the speaker `id` since `start`.
    private func lines(about id: String, since start: Date) throws -> [String] {
        let store = try OSLogStore(scope: .currentProcessIdentifier)
        let ours = NSPredicate(format: "subsystem == %@ AND category == %@", "com.khvolume.app", "SSC")
        return try store.getEntries(at: store.position(date: start), matching: ours)
            .map(\.composedMessage)
            .filter { $0.hasPrefix("\(id): ") }
    }

    private func ask(_ link: SpeakerLink, times: Int) async -> [Bool] {
        var answered: [Bool] = []
        for _ in 0..<times {
            let result = await link.send { SSCMessage.outputQuery($0) }
            answered.append((try? result.get()) != nil)
        }
        return answered
    }

    /// A slider being dragged asks once for each frame, and every one of those fails the same way.
    @Test("a speaker that stops answering is logged once, and once when it answers again")
    func oncePerOutage() async throws {
        let id = "log-\(UUID().uuidString)"
        let start = Date()
        var server = try FakeSSCServer()
        let port = server.port
        let link = SpeakerLink(speaker: Speaker(id: id, address: "::1"), interface: "lo0", port: port, timeout: 1)

        #expect(await ask(link, times: 2) == [true, true])
        server.stop()
        #expect(await ask(link, times: 5) == [false, false, false, false, false])
        server = try FakeSSCServer(port: port)
        #expect(await ask(link, times: 2) == [true, true])
        server.stop()
        #expect(await ask(link, times: 3) == [false, false, false])

        // Read once, at the end: reading the log takes about a second.
        let refused = #"\#(id): connect("Connection refused")"#
        #expect(try lines(about: id, since: start) == [refused, "\(id): answers again", refused])
    }
}
