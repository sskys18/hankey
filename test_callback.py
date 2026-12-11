"""Exercise the production callback with fake events, never macOS input APIs."""

from pathlib import Path
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parent
source = (ROOT / "main.swift").read_text()
callback = source[source.index("let callback: CGEventTapCallBack"):source.index("\nlet mask =")]
stubs = r'''
enum CGEventType { case keyDown, keyUp, tapDisabledByTimeout, tapDisabledByUserInput }
enum Field { case keyboardEventKeycode, keyboardEventAutorepeat }
final class CFMachPort {}
final class CGEvent {
    var type: CGEventType
    var fields: [Field: Int64]
    static var enables = 0
    init(_ type: CGEventType = .keyDown, code: Int64 = 80, repeatValue: Int64 = 0) {
        self.type = type
        fields = [.keyboardEventKeycode: code, .keyboardEventAutorepeat: repeatValue]
    }
    func getIntegerValueField(_ field: Field) -> Int64 { fields[field] ?? 0 }
    static func tapEnable(tap: CFMachPort, enable: Bool) { if enable { enables += 1 } }
}
typealias CGEventTapCallBack = (Int, CGEventType, CGEvent, Int?) -> Unmanaged<CGEvent>?
final class TISInputSource {}
let abc = TISInputSource(), korean = TISInputSource()
let koreanID = "korean", abcID = "abc"
var current = abcID
var selects: [String] = []
func currentID() -> String { current }
func TISSelectInputSource(_ s: TISInputSource) {
    current = s === korean ? koreanID : abcID
    selects.append(current)
}
let f19KeyCode: Int64 = 80
var tap: CFMachPort? = CFMachPort()
'''
checks = r'''
let disabled = CGEvent(.tapDisabledByUserInput)
precondition(callback(0, .tapDisabledByUserInput, disabled, nil)?.takeUnretainedValue() === disabled)
precondition(CGEvent.enables == 0)
let timeout = CGEvent(.tapDisabledByTimeout)
precondition(callback(0, .tapDisabledByTimeout, timeout, nil)?.takeUnretainedValue() === timeout)
precondition(CGEvent.enables == 1)
let unrelated = CGEvent(code: 12)
precondition(callback(0, .keyDown, unrelated, nil)?.takeUnretainedValue() === unrelated)
precondition(selects.isEmpty)
// F19 down toggles and is swallowed; repeat and up are swallowed without toggling.
precondition(callback(0, .keyDown, CGEvent(), nil) == nil)
precondition(selects == ["korean"])
precondition(callback(0, .keyDown, CGEvent(repeatValue: 1), nil) == nil)
precondition(callback(0, .keyUp, CGEvent(.keyUp), nil) == nil)
precondition(selects == ["korean"])
precondition(callback(0, .keyDown, CGEvent(), nil) == nil)
precondition(selects == ["korean", "abc"])
print("HanKey callback checks passed (fake events only)")
'''

scratch = ROOT / "evidence" / "callback-tests"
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
