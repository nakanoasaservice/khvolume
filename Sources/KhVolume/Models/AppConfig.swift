import Foundation

/// The user's settings. The keys are the names the settings were first stored under, so that a
/// stored config still decodes after a property is renamed.
struct AppConfig: Codable, Equatable {
    var networkInterface: String?
    /// The highest level the user lets the app set.
    var levelLimit: Double = SpeakerOutput.levelRange.upperBound
    /// How far one hotkey press moves the level.
    var levelStep: Double = 1
    var allowsIncreaseWhileUnbalanced: Bool = false
    /// When the keyboard's volume keys set the speakers' level instead of the Mac's volume; nil
    /// leaves the keys to the Mac.
    /// Optional, so a config stored before this setting existed still decodes.
    var volumeKeys: VolumeKeysScope?

    enum CodingKeys: String, CodingKey {
        case networkInterface = "interface"
        case levelLimit = "maxVolumeLimit"
        case levelStep = "volumeStep"
        case allowsIncreaseWhileUnbalanced = "allowForceOnMismatch"
        case volumeKeys
    }

    /// `levelLimit`, kept within what a speaker accepts.
    var maxLevel: Double {
        levelLimit.clamped(to: SpeakerOutput.levelRange)
    }
}
