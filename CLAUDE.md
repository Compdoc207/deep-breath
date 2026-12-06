# Deep Breath

macOS SwiftUI menu bar app (Swift package, macOS 14+). Spec: https://claude.ai/artifact/XCphyxYAt49eUoMhvR6JHh
(a Claude Doc). Mockup: https://claude.ai/artifact/XKP74CcHFps82DYs7F7Bp2.

- Build the app: `./scripts/build-app.sh` (output `build/Deep Breath.app`). Build and open: `./scripts/run.sh`.
- Compile check only: `swift build`.
- Phase 1 (Breathe, apps only) is in place. Later phases (tabs, Safari, app lanes, sweep, clean score, polish) are in the spec.
- Design rules: the Tactile Scandinavian Paper colours and type in `Theme.swift`. No gradients, shadows, pills or glows.
- Testing rule: ask Kev before quitting any app. Keep Practice run on while testing unless he says otherwise.
- Never force-quit. Never run `sudo purge`.
