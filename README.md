# Standup

A tiny native macOS menu-bar app that reminds you to stand up at a chosen
interval.

Standup starts a fresh timer when it launches or your Mac wakes. It cancels the
timer when your Mac sleeps and sends a local notification every selected number
of minutes while the Mac remains awake.

## Requirements

- macOS 13 or newer
- Xcode Command Line Tools

## Build and run

```sh
./Scripts/build-app.sh
open dist/Standup.app
```

On first launch, allow notifications. The app automatically registers itself as
a login item so it can resume reminders after future logins.

To keep the app in a stable location, copy `dist/Standup.app` to
`/Applications` before opening it for the first time.

## Develop

```sh
swift test
swift build
```

Open `Package.swift` in Xcode for editing and debugging.

The editable 1024px app-icon master is stored at
`Resources/AppIcon.png`; the packaged macOS icon is
`Resources/AppIcon.icns`.
