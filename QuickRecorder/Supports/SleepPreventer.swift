//
//  SleepPreventer.swift
//  QuickRecorder
//
//  Created by apple on 2024/12/9.
//

import Foundation
import IOKit.pwr_mgt

class SleepPreventer {
    static let shared = SleepPreventer()
    private var assertionID: IOPMAssertionID = 0
    
    /// One assertion at a time: creating a second would overwrite the ID of the first,
    /// which could then never be released.
    func preventSleep(reason: String) {
        guard assertionID == 0 else { return }
        let type = "PreventUserIdleDisplaySleep" as CFString
        let reason = reason as CFString
        let result = IOPMAssertionCreateWithName(type, IOPMAssertionLevel(kIOPMAssertionLevelOn), reason, &assertionID)
        if result != kIOReturnSuccess { print("Failure to prevent sleep, error: \(result)") }
    }
    
    func allowSleep() {
        guard assertionID != 0 else { return }
        let result = IOPMAssertionRelease(assertionID)
        if result != kIOReturnSuccess { print("Failed to release assertion, error: \(result)") }
        assertionID = 0
    }
}
