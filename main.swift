// Minimal local take on codingnoye/gksdud (MIT): Right Command -> F19, switch input source on key down.
import ApplicationServices
import Foundation

let f19KeyCode: Int64 = 80
let marker: Int64 = 0x676B_7364 // "gksd": tags our own synthesized pulses
var tap: CFMachPort?
setvbuf(stdout, nil, _IOLBF, 0) // launchd log is a file; flush per line

func run(_ path: String, _ arguments: [String]) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    try! process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { fatalError("\(path) exited \(process.terminationStatus)") }
}

// HID mappings are lost on reboot, so re-apply on every launch (LaunchAgent runs at login).
run("/usr/bin/hidutil", ["property", "--set",
    #"{"UserKeyMapping":[{"HIDKeyboardModifierMappingSrc":0x7000000E7,"HIDKeyboardModifierMappingDst":0x70000006E}]}"#])

let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
if !AXIsProcessTrustedWithOptions(prompt) {
    print("waiting for Accessibility permission")
    while !AXIsProcessTrusted() { sleep(1) }
}

// Swallow the physical F19 press/release and post a complete down+up pulse at press time,
// so the system "previous input source" shortcut fires immediately instead of on release.
let callback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout {
        CGEvent.tapEnable(tap: tap!, enable: true)
        return Unmanaged.passUnretained(event)
    }
    if type == .tapDisabledByUserInput {
        return Unmanaged.passUnretained(event)
    }
    guard event.getIntegerValueField(.keyboardEventKeycode) == f19KeyCode,
          event.getIntegerValueField(.eventSourceUserData) != marker else { return Unmanaged.passUnretained(event) }
    if type == .keyDown, event.getIntegerValueField(.keyboardEventAutorepeat) == 0,
       let down = event.copy(), let up = event.copy() {
        up.type = .keyUp
        for pulse in [down, up] {
            pulse.flags = event.flags.intersection([.maskSecondaryFn, .maskNumericPad])
            pulse.setIntegerValueField(.keyboardEventAutorepeat, value: 0)
            pulse.setIntegerValueField(.eventSourceUserData, value: marker)
        }
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
    return nil
}

let mask = (CGEventMask(1) << CGEventType.keyDown.rawValue) | (CGEventMask(1) << CGEventType.keyUp.rawValue)
guard let created = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                      eventsOfInterest: mask, callback: callback, userInfo: nil) else {
    fatalError("CGEvent.tapCreate failed")
}
tap = created
CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(kCFAllocatorDefault, created, 0), .commonModes)
CGEvent.tapEnable(tap: created, enable: true)
print("HanKey running")
CFRunLoopRun()
