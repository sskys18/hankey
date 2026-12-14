# HanKey

HanKey is a macOS background utility that toggles between the ABC and Korean 2-Set input sources when you press Right Command. It maps Right Command to F19, catches F19 key events, switches the active input source on key down, and consumes the mapped event.

## Requirements

- macOS with Swift compiler, `codesign`, `hidutil`, and `launchctl` available.
- The ABC and Korean 2-Set input sources enabled in macOS.
- Accessibility permission for `/Applications/HanKey.app` so it can monitor keyboard events.
- A local signing identity matching the `codesign` argument in `install.sh`, or a local edit to use a signing identity available on your Mac.

## Install

The installer changes the macOS input-source shortcut, creates an app in `/Applications`, and registers a LaunchAgent to run it at login. Review these changes before installing. It saves the current system shortcut to `backup/hotkey60.xml` the first time it runs; keep that file for uninstall.

```bash
git clone https://github.com/sskys18/hankey.git
cd hankey
./install.sh
```

When prompted, allow HanKey under System Settings, Privacy & Security, Accessibility. The app waits for this permission. After installation, press Right Command to switch input sources. HanKey starts at login through its LaunchAgent. Its log is written to `tmp/hankey.log` in the repository directory.

## Verify the callback logic

The callback test uses fake keyboard events and does not change the active input source or install the app. It requires Python 3 and the Swift compiler:

```bash
python3 test_callback.py
```

## Uninstall and restore settings

Keep `backup/hotkey60.xml` until removal is complete. From the repository directory, run:

```bash
./uninstall.sh
```

The uninstaller stops and removes the LaunchAgent and app, clears the current `hidutil` user key mappings, and restores the saved system shortcut. Clearing `hidutil` mappings affects all user-defined HID mappings, not only HanKey's Right Command mapping. Record any other custom mappings before uninstalling so they can be reapplied afterward.