import IOKit.pwr_mgt

/// Prevents idle sleep and the screensaver while the macro runs.
final class KeepAwake {
    private var id: IOPMAssertionID = 0
    private var active = false

    func begin() {
        guard !active else { return }
        active = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                             IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                             "Driftline macro running" as CFString, &id) == kIOReturnSuccess
    }

    func end() {
        guard active else { return }
        IOPMAssertionRelease(id)
        active = false
    }
}
