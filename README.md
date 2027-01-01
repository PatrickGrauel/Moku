# Moku

A Mac menu bar app that protects study time: a target, a real deadline, and only the apps you need.

## Install

Needs macOS 14 or later and Apple's developer tools (`xcode-select --install`).

```bash
git clone https://github.com/PatrickGrauel/Moku.git && cd Moku && scripts/build-app.sh && open build/Moku.app
```

Moku appears in the menu bar as 木. Choose the apps you need while studying in Settings (the gear); all others are hidden during a session.

### Update

The install command only works once. To get the latest version, quit Moku (in Settings > General, or under ••• in older versions), then run this in the `Moku` folder you cloned:

```bash
git pull && scripts/build-app.sh && open build/Moku.app
```

## Develop

- Build: `scripts/build-app.sh`, then open `build/Moku.app`
- Icon: `scripts/make-icon.sh` redraws it from `Sources/Thor/Mark.swift`
- Test: `swift test`
- Data: `~/Library/Application Support/Thor` (plain JSON; the app was called Thor before, and the code still is)

## How it works

Between sessions, Moku notes the name of the app in front so the day timeline can show where time went.
This stays on your Mac, is kept for 30 days, and can be switched off or deleted in Settings.

In Zen, Moku allows single websites and videos. For that it reads the address of the visible tab during a
session, using macOS Accessibility, and only compares it with your list. Other browsers are blocked entirely.

Opening a blocked app brings up a full-screen reminder of your task. Blocked apps are hidden, not quit, so unsaved work is safe. Force-quitting Moku stops the blocking;
reopening it before the deadline resumes the session.

## Licence

[MIT](LICENSE)
