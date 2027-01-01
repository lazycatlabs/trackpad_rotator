import CoreAudio
import Foundation

/// The input level of the microphone the Mac is using. macOS has no key for it, so this goes through Core Audio,
/// which doesn't need the Microphone permission for it. A call can block while a device wakes up: stay off the main thread.
enum MicrophoneLevel {
    /// What the last step asked for, and what the microphone made of it: each has its own set of levels and takes the
    /// nearest. The next step goes on from what was asked, or fine steps could keep rounding back to the same level.
    /// `microphone` is the device and the controls the levels belong to.
    private static let last = Locked<(microphone: [UInt32], asked: [Float], got: [Float], at: Double)?>(nil)
    /// How long a microphone can take to show the level it was asked for, in seconds. A level that changes later
    /// than that was changed by something else.
    private static let settleTime = 0.5

    /// Whether the microphone in use has a level to set. Virtual ones and an iPhone's, for example, don't.
    static var isAdjustable: Bool { device.map { !controls(of: $0).isEmpty } ?? false }

    /// Moves the level one step. False if that changed nothing: it's at the end already, or can't be set.
    static func step(up: Bool, fine: Bool) -> Bool {
        guard let device else { return false }
        let controls = controls(of: device)
        return step(up: up, fine: fine, of: [device] + controls, at: ProcessInfo.processInfo.systemUptime, read: {
            let levels = levels(of: device, controls)
            return levels.count == controls.count ? levels : []
        }, write: { asked in
            zip(controls, asked).map { control, level in
                var address = volume(control), level = level
                return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float>.size), &level) == noErr
            }.allSatisfy { $0 }
        })
    }

    /// The same for a microphone that's reached through `read` and `write`, which says whether every channel took its level.
    static func step(up: Bool, fine: Bool, of microphone: [UInt32], at time: Double,
                     read: () -> [Float], write: ([Float]) -> Bool) -> Bool {
        let now = read()
        guard !now.isEmpty else { return false }
        let last = last.get().flatMap { $0.microphone == microphone && ($0.got == now || time - $0.at < settleTime) ? $0 : nil }
        let from = last?.asked ?? now
        let asked = stepped(from, up: up, fine: fine)
        guard asked != from else { return false }
        let done = write(asked), got = read()
        // After a failed write the next step starts from the real levels.
        self.last.set(done ? (microphone, asked, got, time) : nil)
        // Compared with what the last step saw, so a change that shows up late still counts.
        return got != last?.got ?? now
    }

    /// Each channel's level one step on: 1/16 of the range like the volume keys, or 1/64. The loudest channel moves
    /// by the step and the others in proportion, which keeps their balance. From silence they all rise together.
    static func stepped(_ levels: [Float], up: Bool, fine: Bool) -> [Float] {
        let loudest = levels.max() ?? 0, step: Float = fine ? 1 / 64 : 1 / 16
        let target = min(max(loudest + (up ? step : -step), 0), 1)
        return levels.map { loudest > 0 ? $0 / loudest * target : target }
    }

    // MARK: - Core Audio

    /// Looked up every time: it changes when headphones connect.
    private static var device: AudioObjectID? {
        let system = AudioObjectID(kAudioObjectSystemObject)
        let address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        let id = read(address, of: system, as: AudioObjectID(kAudioObjectUnknown))
        return id == kAudioObjectUnknown ? nil : id
    }

    /// The main level control, or else those of the left and right channel (the same one on a mono microphone).
    private static func controls(of device: AudioObjectID) -> [AudioObjectPropertyElement] {
        func canSet(_ control: AudioObjectPropertyElement) -> Bool {
            var address = volume(control), settable: DarwinBoolean = false
            return AudioObjectHasProperty(device, &address)
                && AudioObjectIsPropertySettable(device, &address, &settable) == noErr && settable.boolValue
        }
        if canSet(kAudioObjectPropertyElementMain) { return [kAudioObjectPropertyElementMain] }
        let address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyPreferredChannelsForStereo,
                                                 mScope: kAudioObjectPropertyScopeInput,
                                                 mElement: kAudioObjectPropertyElementMain)
        let (left, right) = read(address, of: device, as: (UInt32(1), UInt32(2))) ?? (1, 2)
        return (left == right ? [left] : [left, right]).filter(canSet)
    }

    private static func levels(of device: AudioObjectID, _ controls: [AudioObjectPropertyElement]) -> [Float] {
        controls.compactMap { read(volume($0), of: device, as: Float(0)) }
    }

    private static func volume(_ control: AudioObjectPropertyElement) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar,
                                   mScope: kAudioObjectPropertyScopeInput, mElement: control)
    }

    private static func read<T: BitwiseCopyable>(_ address: AudioObjectPropertyAddress, of object: AudioObjectID, as empty: T) -> T? {
        var address = address, value = empty, size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }
}
