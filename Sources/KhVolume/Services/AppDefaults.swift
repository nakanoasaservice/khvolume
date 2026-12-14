import Foundation

/// App settings, stored in UserDefaults. (The scanned speaker list is `SpeakerDirectory`.)
enum AppDefaults {
    private static let configKey = "config"

    static func loadConfig(from defaults: UserDefaults = .standard) -> AppConfig {
        let stored = defaults.object(forKey: configKey)
        let config = stored.flatMap(decoded) ?? AppConfig()
        // What is stored is kept in the form of this version: nothing may be there yet, or what
        // is there comes from a version with other settings, whose values are not read.
        if (stored as? NSDictionary) != (propertyList(config) as? NSDictionary) {
            saveConfig(config, to: defaults)
        }
        return config
    }

    static func saveConfig(_ config: AppConfig, to defaults: UserDefaults = .standard) {
        guard let object = propertyList(config) else { return }
        defaults.set(object, forKey: configKey)
    }

    // A plist dictionary and not data, so `defaults read` shows readable values.

    private static func propertyList(_ config: AppConfig) -> Any? {
        guard let data = try? PropertyListEncoder().encode(config) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil)
    }

    private static func decoded(_ propertyList: Any) -> AppConfig? {
        guard let data = try? PropertyListSerialization.data(
            fromPropertyList: propertyList, format: .binary, options: 0
        ) else { return nil }
        return try? PropertyListDecoder().decode(AppConfig.self, from: data)
    }
}
