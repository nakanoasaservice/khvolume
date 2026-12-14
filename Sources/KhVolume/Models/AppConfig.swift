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
    ///
    /// A new config starts with the keys taken. Nil is stored as no value at all, which is also
    /// what a config from before this setting has: so an update from such a version leaves the
    /// keys to the Mac, and that config still decodes.
    var volumeKeys: VolumeKeysScope? = .anyOutput
    /// What `volumeKeys` was when the keys were turned off, and what it goes back to when they are
    /// turned on again. Nil while they are on, and in a config that never had them off.
    var volumeKeysWhileOff: VolumeKeysScope?

    enum CodingKeys: String, CodingKey {
        case networkInterface = "interface"
        case levelLimit = "maxVolumeLimit"
        case levelStep = "volumeStep"
        case allowsIncreaseWhileUnbalanced = "allowForceOnMismatch"
        case volumeKeys
        case volumeKeysWhileOff
    }

    /// `levelLimit`, kept within what a speaker accepts.
    var maxLevel: Double {
        levelLimit.clamped(to: SpeakerOutput.levelRange)
    }
}
