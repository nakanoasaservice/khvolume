import Foundation

/// The speakers found by the last scan, kept in UserDefaults as `{"<mDNS name>": "<IPv6 address>", …}`
/// so the app can connect at launch without a scan.
///
/// Unchecked, because `UserDefaults` is not marked `Sendable`. It is safe to use from any thread.
struct SpeakerDirectory: @unchecked Sendable {
    private static let key = "speakers"

    var defaults: UserDefaults = .standard

    /// Speakers sorted by mDNS name; empty when nothing has been scanned yet.
    func load() -> [Speaker] {
        let entries = defaults.dictionary(forKey: Self.key) as? [String: String] ?? [:]
        return entries.map { Speaker(id: $0.key, address: $0.value) }.sorted { $0.id < $1.id }
    }

    /// Stores a scan result. An empty result keeps the existing list (the speakers may just be off).
    func store(_ speakers: [Speaker]) {
        guard !speakers.isEmpty else { return }
        defaults.set(Dictionary(speakers.map { ($0.id, $0.address) }) { _, last in last }, forKey: Self.key)
    }
}
