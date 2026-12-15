# iikb

Always lowercase. An iOS keyboard (UIKit, Swift 6, iOS 26+) that types like Apple’s, with its own look.

Read the guide in the module you change, where present. Its `Package.swift` sets the import boundaries.

- `KeyboardCore` owns behavior across iOS, Android and the WebAssembly demo. Drive it with touches and host events such as `textDidChange`. Don’t use delays to infer what happened.
- `KeyboardUI` draws, plays feedback and forwards events. `FullKeyboard` connects the extension to iOS. The [website](web/AGENTS.md) has its own JavaScript keyboard.
- Never use a Bluetooth microphone unless selected in Settings › Microphone.

## Verify

Use the [verify skill](.claude/skills/verify/SKILL.md). See [scripts](scripts/AGENTS.md) for simulator, evaluation and release details.

| Change | From the repo root on Linux |
| --- | --- |
| Swift | `scripts/format`, then `scripts/coretest` for Core and `scripts/check` for the unsigned iPhone build |
| TypeScript | `bun run check` |
| Keyboard appearance | `scripts/stage list` lists scenes. `scripts/ci 'scripts/stage menu'` uploads the checkout, including uncommitted work, to a temporary branch. |

Test behavior in process in `KeyboardCoreTests` or `KeyboardUITests`. Reserve `UITests/ExtensionTests.swift` for installed-extension behavior. No fixed sleeps, doubles, retries or raised timeouts.

Never read held-out data while fixing what it scores or edit it to suit a result. Keep tuning and evaluation text separate.

Give each new keyboard state a scene in `App/Stage/` using made-up data. Compare light and dark at phone size with the best app for the job, then zoom in on the text. Give a new kind of view its own primitive. Measure key geometry against Apple’s with `scripts/shotdiff.py`.

## Land changes

- Sign commits and commit straight to main. Enable the pre-push hook with `git config core.hooksPath scripts/hooks` and fix public review findings. For visible changes add one short `Changelog:` trailer.
- **Pushing to main can publish a build and install it automatically.** Never install on Bassim’s devices yourself. Restore a backup only after the device has a build from the install link.
- Limit comments to a one-line `WARNING:` about an external pitfall, with a link where available. Prefer a check for repeated mistakes. Keep rules enforced by checks out of agent guides.
