// Minimal local take on codingnoye/gksdud (MIT): Right Command -> F19, switch input source on key down.
import ApplicationServices
import Carbon
import Foundation

let f19KeyCode: Int64 = 80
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

// Swallow F19 and toggle ABC <-> Korean directly via TIS on key down (no system hotkey round-trip).
let abcID = "com.apple.keylayout.ABC"
let koreanID = "com.apple.inputmethod.Korean.2SetKorean"
func source(_ id: String) -> TISInputSource {
    let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
    guard let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource],
          let first = list.first else { fatalError("input source \(id) not enabled") }
    return first
}
let abc = source(abcID), korean = source(koreanID)
// Idle background daemons get App Nap / timer throttling; a switch is user-facing input.
let activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "input source switch")
func currentID() -> String {
    let current = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
    return Unmanaged<CFString>.fromOpaque(TISGetInputSourceProperty(current, kTISPropertyInputSourceID)).takeUnretainedValue() as String
}

let callback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout {
        CGEvent.tapEnable(tap: tap!, enable: true)
        return Unmanaged.passUnretained(event)
    }
    if type == .tapDisabledByUserInput {
        return Unmanaged.passUnretained(event)
    }
    guard event.getIntegerValueField(.keyboardEventKeycode) == f19KeyCode else { return Unmanaged.passUnretained(event) }
    if type == .keyDown, event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
        TISSelectInputSource(currentID() == koreanID ? abc : korean)
    }
    return nil
}

// First TIS lookup in a process cost 57ms in measurement; pay it at launch, not on the first switch.
_ = currentID()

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
