import Foundation
import OSLog

/// The long-lived SSC connection to one speaker.
///
/// The connection opens on first use and is reused for later requests; a request that fails on a
/// reused connection is retried once on a fresh one. An actor, so requests never interleave and
/// replies come back in the order the requests were made.
actor SpeakerLink {
    struct Reply: Equatable, Sendable {
        /// The speaker's mDNS service name.
        let id: String
        /// SSC device name.
        let name: String
        let text: String
        /// What `text` says about the speaker's own output; nil when it says nothing about it.
        let output: SSCMessage.Output?
    }

    /// Builds a message about the speaker's own output, which not every device keeps at the same node.
    typealias Message = @Sendable (SSCMessage.OutputNode) -> String

    let speaker: Speaker
    private let socket: SSCSocket
    private let queue: DispatchSerialQueue
    /// Device name from SSC, asked once for the life of the link.
    private var name: String?
    /// Where the device keeps its own output, worked out once for the life of the link.
    private var node: SSCMessage.OutputNode?
    /// Why the speaker does not answer, as last written to the log; nil while it answers.
    private var loggedFailure: String?

    init(speaker: Speaker, interface: String, port: UInt16 = 45, timeout: TimeInterval = 3) {
        self.speaker = speaker
        socket = SSCSocket(address: speaker.address, interface: interface, port: port, timeout: timeout)
        queue = DispatchSerialQueue(label: "com.khvolume.ssc.\(speaker.address)")
    }

    /// The link runs on a queue of its own, not on the threads all tasks share: a request waits
    /// for the speaker's answer, for as long as the timeout lets it, and would hold one of them up.
    nonisolated var unownedExecutor: UnownedSerialExecutor {
        queue.asUnownedSerialExecutor()
    }

    func send(_ message: Message) -> Result<Reply, SpeakerError> {
        do {
            return .success(try sendNow(message))
        } catch {
            return .failure(error)
        }
    }

    /// Closes the connection; the next request reconnects.
    func close() {
        socket.close()
    }

    private func sendNow(_ message: Message) throws(SpeakerError) -> Reply {
        let name = try deviceName()
        let node = try outputNode()
        let text = try exchange(message(node))
        if SSCMessage.isError(text) { throw .rejected(speaker: name, reply: text) }
        return Reply(id: speaker.id, name: name, text: text, output: SSCMessage.parseOutput(text, node: node))
    }

    private func deviceName() throws(SpeakerError) -> String {
        if let name { return name }
        let asked = SSCMessage.parseDeviceName(try exchange(SSCMessage.deviceNameQuery)) ?? speaker.address
        name = asked
        return asked
    }

    /// Asks the device what it is. A device that does not say is treated as a plain speaker.
    /// The fields are asked one at a time, as khtool does.
    private func outputNode() throws(SpeakerError) -> SSCMessage.OutputNode {
        if let node { return node }
        let product = SSCMessage.parseProduct(try exchange(SSCMessage.productQuery))
        // Only a KH 750's node depends on its firmware.
        let version = product == SSCMessage.OutputNode.kh750
            ? SSCMessage.parseVersion(try exchange(SSCMessage.versionQuery))
            : nil
        let found = SSCMessage.OutputNode(product: product, version: version)
        node = found
        return found
    }

    private func exchange(_ message: String) throws(SpeakerError) -> String {
        do {
            let reply = try request(message)
            if loggedFailure != nil {
                loggedFailure = nil
                Logger.ssc.notice("\(self.speaker.id, privacy: .public): answers again")
            }
            return reply
        } catch {
            // The popover only says "not responding"; the cause (timeout, no route…) goes to the log.
            // Once, until the speaker answers again or the cause changes: every request made
            // meanwhile fails the same way, and a slider being dragged makes one for each frame.
            let failure = String(describing: error)
            if failure != loggedFailure {
                loggedFailure = failure
                Logger.ssc.error("\(self.speaker.id, privacy: .public): \(failure, privacy: .public)")
            }
            socket.close()
            throw .unreachable(speaker: name ?? speaker.address)
        }
    }

    /// Over the open connection, or over a fresh one when there is none or it went stale (speaker
    /// rebooted, cable replugged…).
    private func request(_ message: String) throws(SSCSocket.Failure) -> String {
        if socket.isOpen, let reply = try? socket.request(message) {
            return reply
        }
        try socket.open()
        return try socket.request(message)
    }
}
