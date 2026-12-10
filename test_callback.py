"""Exercise the production callback with fake events, never macOS input APIs."""

from pathlib import Path
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parent
source = (ROOT / "main.swift").read_text()
callback = source[source.index("let callback: CGEventTapCallBack"):source.index("\nlet mask =")]
stubs = r'''
enum CGEventType { case keyDown, keyUp, tapDisabledByTimeout, tapDisabledByUserInput }
enum Field { case keyboardEventKeycode, eventSourceUserData, keyboardEventAutorepeat }
enum Flag { case maskSecondaryFn, maskNumericPad, command }
enum TapLocation { case cghidEventTap }
final class CFMachPort {}
final class CGEvent {
    var type: CGEventType
    var flags: Set<Flag> = [.command, .maskSecondaryFn]
    var fields: [Field: Int64]
    static var posts: [CGEvent] = []
    static var enables = 0
    init(_ type: CGEventType = .keyDown, code: Int64 = 80, marker: Int64 = 0, repeatValue: Int64 = 0) {
        self.type = type
        fields = [.keyboardEventKeycode: code, .eventSourceUserData: marker, .keyboardEventAutorepeat: repeatValue]
    }
    func getIntegerValueField(_ field: Field) -> Int64 { fields[field] ?? 0 }
    func setIntegerValueField(_ field: Field, value: Int64) { fields[field] = value }
    func copy() -> CGEvent? {
        let event = CGEvent(type)
        event.fields = fields
        event.flags = flags
        return event
    }
    func post(tap: TapLocation) { CGEvent.posts.append(self) }
    static func tapEnable(tap: CFMachPort, enable: Bool) { if enable { enables += 1 } }
}
typealias CGEventTapCallBack = (Int, CGEventType, CGEvent, Int?) -> Unmanaged<CGEvent>?
let f19KeyCode: Int64 = 80
let marker: Int64 = 0x676B_7364
var tap: CFMachPort? = CFMachPort()
'''
checks = r'''
let disabled = CGEvent(.tapDisabledByUserInput)
precondition(callback(0, .tapDisabledByUserInput, disabled, nil)?.takeUnretainedValue() === disabled)
precondition(CGEvent.enables == 0 && CGEvent.posts.isEmpty)
let timeout = CGEvent(.tapDisabledByTimeout)
precondition(callback(0, .tapDisabledByTimeout, timeout, nil)?.takeUnretainedValue() === timeout)
precondition(CGEvent.enables == 1)
let unrelated = CGEvent(code: 12)
precondition(callback(0, .keyDown, unrelated, nil)?.takeUnretainedValue() === unrelated)
let synthetic = CGEvent(marker: marker)
precondition(callback(0, .keyDown, synthetic, nil)?.takeUnretainedValue() === synthetic)
precondition(CGEvent.posts.isEmpty)
precondition(callback(0, .keyDown, CGEvent(), nil) == nil)
precondition(CGEvent.posts.count == 2)
precondition(CGEvent.posts[0].type == .keyDown && CGEvent.posts[1].type == .keyUp)
for event in CGEvent.posts {
    precondition(event.fields[.eventSourceUserData] == marker)
    precondition(event.fields[.keyboardEventAutorepeat] == 0)
    precondition(event.flags == [.maskSecondaryFn])
}
CGEvent.posts = []
precondition(callback(0, .keyDown, CGEvent(repeatValue: 1), nil) == nil)
precondition(callback(0, .keyUp, CGEvent(.keyUp), nil) == nil)
precondition(CGEvent.posts.isEmpty)
print("HanKey callback checks passed (fake events only)")
'''

scratch = ROOT / ".gjc" / "evidence" / "callback-tests"
scratch.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(dir=scratch) as directory:
    directory = Path(directory)
    swift = directory / "callback.swift"
    binary = directory / "callback-tests"
    swift.write_text(stubs + "\n" + callback + "\n" + checks)
    subprocess.run([
        "/usr/bin/swiftc", "-module-cache-path", str(directory / "module-cache"),
        str(swift), "-o", str(binary),
    ], check=True)
    subprocess.run([str(binary)], check=True)
