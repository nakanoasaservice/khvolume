/// What the Mac has to be playing through for the keyboard's volume keys to set the speakers'
/// level instead of the Mac's volume.
enum VolumeKeysScope: Codable, Hashable {
    /// Anything: the keys are always the speakers'. For when the sound reaches the speakers some
    /// other way than through the Mac's output, or the Mac's own volume is never wanted.
    case anyOutput
    /// Only this device, so the keys still work as usual for the Mac's speakers or headphones.
    case output(device: AudioOutputDevice)
}
