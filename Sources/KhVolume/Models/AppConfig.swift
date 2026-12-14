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

/// Who the keyboard's volume keys belong to. A new install gives them to the speakers.
struct VolumeKeysSetting: Codable, Equatable {
    var mode: VolumeKeysMode = .speakers
    /// The device `.speakersOnDevice` is about. Kept in the other modes, for going back to it.
    var device: AudioOutputDevice?
}

enum VolumeKeysMode: String, Codable {
    /// The keys set the speakers' level, whatever the Mac plays through. For when the sound
    /// reaches the speakers some other way than through the Mac's output, or the Mac's own
    /// volume is never wanted.
    case speakers
    /// They do only while the Mac plays through the chosen device, so that they still work as
    /// usual for the Mac's speakers or headphones.
    case speakersOnDevice = "speakers_on_device"
    /// The keys are left to the Mac.
    case mac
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
        mode = stored.value(.mode, or: mode)
        device = stored.value(.device, or: device)
    }
}

extension KeyedDecodingContainer {
    /// The value stored for `key`, or `fallback` when there is none or it cannot be read.
    fileprivate func value<Value: Decodable>(_ key: Key, or fallback: Value) -> Value {
        (try? decodeIfPresent(Value.self, forKey: key)) ?? fallback
    }
}
