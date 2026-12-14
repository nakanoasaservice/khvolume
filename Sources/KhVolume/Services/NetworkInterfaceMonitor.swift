import Foundation
import SystemConfiguration

/// Tells when a network port changes. Abstracted so tests can stand in for the system.
@MainActor
protocol NetworkInterfaceMonitor: AnyObject {
    /// Called when a port gains or loses link, or its addresses change: with its BSD name, and
    /// whether it has link now.
    var onChange: (@MainActor (_ interface: String, _ hasLink: Bool) -> Void)? { get set }

    func start()
}

/// Watches what the system publishes about each port: its link, and its IPv6 addresses, which
/// are what the speakers are reached from.
///
/// Not `NWPathMonitor`: that follows the route to the internet. It reports every change in the
/// quality of the Wi-Fi signal, and says nothing about a port that has only link-local
/// addresses, as the one the speakers are on can be.
final class SystemNetworkInterfaceMonitor: NetworkInterfaceMonitor {
    var onChange: (@MainActor (String, Bool) -> Void)?

    private var store: SCDynamicStore?

    func start() {
        guard store == nil else { return }
        var context = SCDynamicStoreContext()
        context.info = Unmanaged.passUnretained(self).toOpaque()
        guard let store = SCDynamicStoreCreate(nil, "KH Volume" as CFString, interfaceChangeCallback, &context)
        else { return }
        let patterns = [kSCEntNetLink, kSCEntNetIPv6].map { Self.key(kSCCompAnyRegex as String, $0) }
        // On the main queue, so the callback runs on the main thread.
        guard SCDynamicStoreSetNotificationKeys(store, nil, patterns as CFArray),
              SCDynamicStoreSetDispatchQueue(store, .main)
        else { return }
        self.store = store
    }

    /// For tests: in the app the monitor lives as long as the app, and is never stopped.
    func stop() {
        guard let store else { return }
        SCDynamicStoreSetDispatchQueue(store, nil)
        self.store = nil
    }

    fileprivate func report(_ changedKeys: [String]) {
        for interface in Self.interfaces(in: changedKeys) {
            onChange?(interface, hasLink(interface))
        }
    }

    /// A port that is gone has no link.
    private func hasLink(_ interface: String) -> Bool {
        let link = SCDynamicStoreCopyValue(store, Self.key(interface, kSCEntNetLink)) as? [String: Any]
        return link?[kSCPropNetLinkActive as String] as? Bool ?? false
    }

    /// `State:/Network/Interface/<interface>/<entity>`
    private static func key(_ interface: String, _ entity: CFString) -> CFString {
        SCDynamicStoreKeyCreateNetworkInterfaceEntity(nil, kSCDynamicStoreDomainState, interface as CFString, entity)
    }

    /// The ports that `changedKeys` are about, each one once.
    static func interfaces(in changedKeys: [String]) -> [String] {
        var interfaces: [String] = []
        for key in changedKeys {
            let parts = key.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 5, parts[1] == "Network", parts[2] == "Interface" else { continue }
            let interface = String(parts[3])
            if !interfaces.contains(interface) { interfaces.append(interface) }
        }
        return interfaces
    }
}

/// A C function, as the dynamic store requires; `info` is the monitor that listens to it.
private func interfaceChangeCallback(_: SCDynamicStore, changedKeys: CFArray, info: UnsafeMutableRawPointer?) {
    guard let info else { return }
    let monitor = Unmanaged<SystemNetworkInterfaceMonitor>.fromOpaque(info).takeUnretainedValue()
    // No keys at all means the system's store was restarted, and says nothing about a port.
    let keys = changedKeys as? [String] ?? []
    // The store's queue is the main queue, so this is the main thread already.
    MainActor.assumeIsolated { monitor.report(keys) }
}
