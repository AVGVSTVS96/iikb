# iikb

An iOS keyboard (UIKit, Swift 6, iOS 26+) that types like Apple's, with its own look. Also on Android (`android/`) and the web (`web/`). The name is always lowercase: `iikb`.

Each module has an AGENTS.md beside its code. Read it before you change that module. What each module may import is set in the `Package.swift` files.

## Working here

- Development happens on this Linux box. The Mac work (simulator, UI tests, screenshots) runs on GitHub's Macs through `scripts/ci '<command>'`, never on Bassim's Mac.
- Commit straight to main. A push to main puts the build on the install link by itself, and his phone may install it automatically. Never install on his devices yourself.
- Prove a change with the `verify` skill (`.claude/skills/verify`).
- If people would notice the change in the app or keyboard, add a `Changelog:` trailer: one short line.
- The pre-push hook runs a reviewer over anything public (docs, README, TestFlight notes, Changelog lines, the app's text). Fix what it flags. Enable the hook with `git config core.hooksPath scripts/hooks`.

```sh
scripts/coretest           # KeyboardCore's tests, here (~25 s)
scripts/check              # builds everything for iPhone, here (a few minutes; one at a time)
scripts/format             # swift format
bun run check              # TypeScript: lint, format, types, tests
scripts/ci scripts/verify  # simulator tests and screenshots on GitHub's Mac
```

Every other script is described in scripts/AGENTS.md.

## Rules no check enforces

Anything a test, a type or a lint enforces is not listed here: its error message explains the fix. When an agent repeats a mistake, prefer adding a check over adding a line here.

- Keyboard behavior lives in `KeyboardCore`. `KeyboardUI` and `web/` only draw, play feedback and forward events.
- Behavior follows events (touches, `textDidChange`), not clocks.
- Held-out sets are never read while you fix what they score, and never edited to suit a result. Text used to tune something never also checks it (scripts/AGENTS.md).
- A surface is done when it holds up next to the best app for the same job (Messages for a chat, Spotlight for search). Check it in screenshots at phone size, zoomed in on the text. A new kind of view gets its own primitive, not the nearest one bent to fit.
- Key geometry is measured against Apple's in the simulator (`scripts/shotdiff.py`), never eyeballed.
- Never use a Bluetooth microphone unless one is picked in Settings › Microphone.
- Restore a backup only once the device has a build from the link.
- Comments only for a footgun from outside iikb: one `WARNING:` line, with a link if there is one. Tests have no fixed sleeps, doubles, retries or raised timeouts.
