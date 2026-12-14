import CoreAudio
import Foundation

/// What the Mac plays sound through. Abstracted, like `NetworkInterfaceMonitor`, so tests can stand
/// in for Core Audio.
@MainActor
protocol AudioOutputMonitor: AnyObject {
    /// Called when the Mac's output device or the list of devices changes.
    var onChange: (@MainActor () -> Void)? { get set }

    func start()

    /// The devices that can play sound.
    func outputDevices() -> [AudioOutputDevice]

    /// The devices sound goes to: the Mac's output device and, when that is an aggregate or
    /// multi-output device, the devices it plays through.
    func currentOutputs() -> [AudioOutputDevice]
}

/// Reads Core Audio, which needs no permission for any of this.
final class SystemAudioOutputMonitor: AudioOutputMonitor {
    var onChange: (@MainActor () -> Void)?

    private var isStarted = false

    /// The listeners are never removed: the monitor lives as long as the app.
    func start() {
        guard !isStarted else { return }
        isStarted = true
        for selector in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDevices] {
            var address = propertyAddress(selector)
            AudioObjectAddPropertyListenerBlock(systemObject, &address, .main) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.onChange?() }
            }
        }
    }

    func outputDevices() -> [AudioOutputDevice] {
        objectIDs(of: systemObject, kAudioHardwarePropertyDevices)
            .filter { !objectIDs(of: $0, kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeOutput).isEmpty }
            .compactMap(outputDevice)
    }

    func currentOutputs() -> [AudioOutputDevice] {
        guard let device = objectIDs(of: systemObject, kAudioHardwarePropertyDefaultOutputDevice).first else {
            return []
        }
        // Only an aggregate has this property; for any other device the list is empty.
        let members = objectIDs(of: device, kAudioAggregateDevicePropertyActiveSubDeviceList)
        return ([device] + members).compactMap(outputDevice)
    }

    private func outputDevice(_ device: AudioObjectID) -> AudioOutputDevice? {
        guard let uid = string(of: device, kAudioDevicePropertyDeviceUID) else { return nil }
        // Some devices pad their name with spaces ("SMSL UAC1 ").
        let name = string(of: device, kAudioObjectPropertyName)?.trimmingCharacters(in: .whitespaces)
        return AudioOutputDevice(uid: uid, name: name ?? uid)
    }
}

private let systemObject = AudioObjectID(kAudioObjectSystemObject)

private func propertyAddress(
    _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
}

/// A property that is one object or a list of them; empty when the object does not have it.
private func objectIDs(
    of object: AudioObjectID,
    _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
) -> [AudioObjectID] {
    var address = propertyAddress(selector, scope: scope)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr else { return [] }
    let stride = MemoryLayout<AudioObjectID>.stride
    var ids = [AudioObjectID](repeating: kAudioObjectUnknown, count: Int(size) / stride)
    guard !ids.isEmpty, AudioObjectGetPropertyData(object, &address, 0, nil, &size, &ids) == noErr else { return [] }
    // The list can have shrunk between the two calls.
    return Array(ids.prefix(Int(size) / stride))
}

private func string(of object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
    var address = propertyAddress(selector)
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    var value: Unmanaged<CFString>?
    guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
    return value?.takeRetainedValue() as String?
}
