/// A device the Mac can play sound through, as listed in System Settings under Sound.
struct AudioOutputDevice: Codable, Hashable, Identifiable {
    /// Core Audio's identifier for the device, the same after a restart.
    let uid: String
    /// Stored with the UID so the settings can name a device that is not plugged in.
    let name: String

    var id: String { uid }

    /// Whether `other` is this device. A USB device without a serial number gets a UID that
    /// names the port it is plugged into, so in another port it is only known by its name.
    func isSameDevice(as other: Self) -> Bool {
        uid == other.uid || name == other.name
    }
}
