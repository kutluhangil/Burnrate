import Foundation
import IOKit.pwr_mgt
import Observation

/// Keeps the Mac from idle sleep while on, like `caffeinate -i`: one power assertion, released when
/// turned off or when the app quits. The display may still sleep.
@MainActor @Observable
public final class KeepAwake {
    public private(set) var isOn = false
    @ObservationIgnored private var assertion: IOPMAssertionID = 0

    public init() {}

    public func set(_ on: Bool) {
        guard on != isOn else { return }
        if on {
            var id: IOPMAssertionID = 0
            let result = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                                                     IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                     "Burnrate Keep Awake" as CFString, &id)
            guard result == kIOReturnSuccess else { return }
            assertion = id
        } else {
            IOPMAssertionRelease(assertion)
            assertion = 0
        }
        isOn = on
    }

    public func toggle() { set(!isOn) }
}
