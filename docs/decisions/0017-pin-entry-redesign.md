# 0017: PIN entry in the redesign's style, and its haptics

**Status:** accepted (2026-12-06). Supersedes two lines of earlier ADRs:
- ADR 0005's "entry looks like the iOS passcode screen" and "PIN Options";
- ADR 0016's note that the PIN screen keeps system controls.

The PIN rules in ADR 0005 are unchanged (what counts as loosening, 5 tries then a one-minute pause, the 24-hour reset, and hash-only storage), with one exception: changing or turning off the PIN now always asks for it.

## Context
After the redesign (ADR 0016), the PIN screens were the last ones still in the iOS passcode style. They had round grey keys with letters under the digits, a system `Form` for the settings screen, and a hidden "PIN Options" dialog for choosing 4 or 6 digits. They looked like a different app, and the haptics were thin:
- every tap built a new generator;
- delete felt the same as a digit;
- a fifth wrong try buzzed the same as the first;
- tries made while paused still shook and buzzed.

The screens were designed on a canvas the maintainer kept out of the repo, as with ADR 0016's handoff.

## Decision
- **Entry (`PasscodeEntry`):**
  - It sits on the warm background, with an icon tile, a Space Grotesk title and the reason underneath.
  - There's one white rounded box per digit, and the next box to fill is outlined in the accent.
  - The keys are white rounded tiles with Space Grotesk digits and no letters, plus a `delete.left` key.
  - A tapped key lights up in the accent at once, holds for about 0.2 s, then fades over 0.4 s. A quick tap ends before the press highlight would show, so the flash is what makes each tap visible.
  - A wrong PIN shows a warning pill under the boxes rather than grey footnote text.
- **Older PINs** (no stored length) still get 4 to 6 boxes and an OK key. Boxes 5 and 6 are dashed until they're reached.
- **Paused:**
  - The pause comes from `SettingsPin.pausedUntil`, so it also shows when the sheet is reopened.
  - The keys are disabled and dimmed, and the pill counts down ("Try again in 0:42").
  - Because the keys are disabled, no tries are made while paused.
- **Success:** the boxes turn blue as the sheet closes. There's no lingering success state, because `enterPin` runs the guarded action straight away.
- **Small phones:** under 680 points of height (667- and 812-point phones), the icon tile is dropped and the keys are shorter.
- **Choosing a PIN:**
  - The 4 or 6 digit choice is always visible, as a segmented control under the boxes on step 1. Changing it clears the entry.
  - The toolbar shows "Step 1 of 2" and "Step 2 of 2".
- **The settings screen:**
  - It's a redesign screen of cards: an on or off card, the "Reset requested" card, a list of what the PIN guards, and the Change and Turn off rows.
  - The list follows the `guarded(loosens:)` calls in `AppModel`. Keep it in step when one is added.
  - It says plainly that the PIN is friction, not a lock.
- **Haptics:**
  - UIKit generators, kept for the life of the screen and prepared ahead of each tap.
  - A digit is a medium impact at full intensity. Delete is a rigid impact at 0.85. A soft impact at 0.7 was tried first and was too faint on a device.
  - The next step is a heavy impact. Wrong is an error notification, and the try that starts a pause is a warning notification. Right is a success notification.
  - Changing the 4 or 6 digit choice gives a selection tick.
  - With Reduce Motion, the shake is skipped but the buzz still plays.
- **Shared code:** `PasscodeResult.settingsPin(_:)` turns a `SettingsPin.Attempt` into the keypad result and the warning text, for both the prompt and sign-in help.

- **Changing or turning off the PIN always asks for it** (`AppModel.requirePin`), even in the 5 minutes after a correct PIN.
  - Other loosening changes still go through in that window, as ADR 0005 says.
  - The maintainer asked for this on 2026-12-06. A phone handed over just after the PIN was typed shouldn't be enough to remove or replace it.

## Consequences
- No change to RewindCore or to what's stored.
- The entry redraws once a second (a `TimelineView`), so the pause can count down and end without a tap.
- Debug builds can open the screens directly: `-SRScreen` with `pin`, `pinOn` (with a reset requested), `pinPrompt`, `pinPaused` or `pinSetup`. The seeded ones set a PIN of 123456 in the Simulator's store.
