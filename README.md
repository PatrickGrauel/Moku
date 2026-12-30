# Thor

A Mac menu bar app that protects study time: a target, a real deadline, and only the apps you need.

- Build: `scripts/build-app.sh`, then open `build/Thor.app`
- Test: `swift test`
- Data: `~/Library/Application Support/Thor` (plain JSON)

Between sessions, Thor notes the name of the app in front so the day timeline can show where time went.
This stays on your Mac, is kept for 30 days, and can be switched off or deleted in Settings.

In Zen, Thor allows single websites and videos. For that it reads the address of the visible tab during a
session, using macOS Accessibility, and only compares it with your list. Other browsers are blocked entirely.

Opening a blocked app brings up a full-screen reminder of your task. Blocked apps are hidden, not quit, so unsaved work is safe. Force-quitting Thor stops the blocking;
reopening it before the deadline resumes the session.
