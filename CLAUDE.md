# Deep Breath

macOS SwiftUI menu bar app (Swift package, macOS 14+). Spec: https://claude.ai/artifact/XCphyxYAt49eUoMhvR6JHh
(a Claude Doc). Mockup: https://claude.ai/artifact/XKP74CcHFps82DYs7F7Bp2.

- Build the app: `./scripts/build-app.sh` (output `build/Deep Breath.app`). Build and open: `./scripts/run.sh`.
- Compile check only: `swift build`.
- In place: breathe (apps), Chrome/Edge tabs (Resources/BrowserExtension + native host in BrowserTabs.swift), Desktop sweep learning run (Sources/DeepBreath/Sweep), guided breath, reflections, journal, timeline, reminders. Next: duplicates/untitled folders, Safari, app lanes, DeepBreathCore split.
- Design rules: the Tactile Scandinavian Paper colours and type in `Theme.swift`. No gradients, shadows, pills or glows.
- Testing rule: ask Kev before quitting any app. Keep Practice run on while testing unless he says otherwise.
- Never force-quit. Never run `sudo purge`.
