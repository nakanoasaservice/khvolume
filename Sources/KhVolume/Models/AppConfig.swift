import Foundation

/// The user's settings, stored under the names they have here.
struct AppConfig: Codable, Equatable {
    var networkInterface: String?
    /// The highest level the user lets the app set.
    var levelLimit: Double = SpeakerOutput.levelRange.upperBound
    /// How far one hotkey press moves the level.
    var levelStep: Double = 1
    var allowsIncreaseWhileUnbalanced = false
    var volumeKeys = VolumeKeysSetting()

    /// `levelLimit`, kept within what a speaker accepts.
    var maxLevel: Double {
        levelLimit.clamped(to: SpeakerOutput.levelRange)
    }
}

/// Whether the keyboard's volume keys set the speakers' level instead of the Mac's volume, and
/// when. A new install has them on, whatever the Mac plays through.
struct VolumeKeysSetting: Codable, Equatable {
    var isOn = true
    /// Kept while the keys are off, for when they are on again.
    var scope: VolumeKeysScope = .anyOutput
}

// MARK: - Reading what is stored

extension AppConfig {
    /// A setting that is not stored, or is stored as something else, takes its default and leaves
    /// the others as they are. So a setting can be added, renamed or dropped without a migration:
    /// at worst that one starts from its default.
    init(from decoder: any Decoder) throws {
        self.init()
        let stored = try decoder.container(keyedBy: CodingKeys.self)
        networkInterface = stored.value(.networkInterface, or: networkInterface)
        levelLimit = stored.value(.levelLimit, or: levelLimit)
        levelStep = stored.value(.levelStep, or: levelStep)
        allowsIncreaseWhileUnbalanced = stored.value(.allowsIncreaseWhileUnbalanced, or: allowsIncreaseWhileUnbalanced)
        volumeKeys = stored.value(.volumeKeys, or: volumeKeys)
    }
}

extension VolumeKeysSetting {
    /// Read like `AppConfig`: what is missing takes its default.
    init(from decoder: any Decoder) throws {
        self.init()
        let stored = try decoder.container(keyedBy: CodingKeys.self)
        isOn = stored.value(.isOn, or: isOn)
        scope = stored.value(.scope, or: scope)
    }
}

extension KeyedDecodingContainer {
    /// The value stored for `key`, or `fallback` when there is none or it cannot be read.
    fileprivate func value<Value: Decodable>(_ key: Key, or fallback: Value) -> Value {
        (try? decodeIfPresent(Value.self, forKey: key)) ?? fallback
    }
}
