# Thor

A Mac menu bar app that protects study time: a target, a real deadline, and only the apps you need.

- Build: `scripts/build-app.sh`, then open `build/Thor.app`
- Test: `swift test`
- Data: `~/Library/Application Support/Thor` (plain JSON)

Opening a blocked app brings up a full-screen reminder of your task. Blocked apps are hidden, not quit, so unsaved work is safe. Force-quitting Thor stops the blocking;
reopening it before the deadline resumes the session.
