# 0016: Redesign: tokens, fonts, paging tabs, card layouts

**Status:** accepted (2026-12-05). Based on a design handoff the maintainer kept out of the repo.

## Decision
- **Look:**
  - Colour tokens live in `Design/Theme.swift`: a warm background (#F4F3EF), white cards, ink text, and an accent of #2F4BD8 (also in `AccentColor`).
  - The handoff only gave light values, so every token has a dark value too, and the app follows the system appearance. The dark "hero" cards stay dark in both.
  - The radii, 20-point screen padding and touch targets follow the handoff.
- **Type:**
  - Space Grotesk for titles and big numbers, Inter for everything else. Both are SIL OFL, bundled and never fetched.
  - The fonts are subset to Latin and symbols (about 850 KB). Space Grotesk SemiBold is cut from the official variable font, since there's no static file for it. `Resources/Fonts/README.md` records how each file was made.
  - Sizes scale with Dynamic Type.
  - A DEBUG check reports a PostScript name that doesn't load, and `scripts/testflight.sh` checks that the archive contains the fonts.
- **Navigation:**
  - The tabs are Home | Stats | Sleep | Settings, four rather than the handoff's three: the maintainer kept Sleep as its own tab.
  - It's a page-style `TabView`, so tabs swipe, under a custom bar whose indicator slides between tabs.
  - One `NavigationStack` wraps the pager, so pushed screens cover it and the bar, and the system swipe-back never competes with paging.
  - The browser and the post-mode countdown stay full-screen covers above everything.
- **Home:**
  - The handoff's dark "Posts seen today" card and a card per platform.
  - The card keeps what the handoff's mockup leaves out: post mode (start, Lock now, set up), session progress, the allowance, and a pill for every lock state.
  - The platform icon is a neutral symbol, not the platform's logo (CLAUDE.md).
  - The chips are the rule pack's own feature titles, so no schema change was needed.
- **Settings:**
  - Each platform's app lock (picker, lock, unlock times, post mode) stays in that platform's settings, as the maintainer asked on 2026-12-01.
  - The Settings tab holds what's global: the PIN, notifications and automatic rule updates. Rule updates moved there from each platform's screen; the rules version still shows per platform.
- **Stats:**
  - `StatsSummary` (RewindCore, tested) computes the average, the change from the previous range, days under average, the streak, the lightest and heaviest days, and the busiest two hours.
  - History starts on the first recorded day.
  - Today is shown but left out of the average, the streak and the lightest and heaviest days.
  - The change figure compares posts per day on finished days with the whole previous range, and only appears once every day of that range has history.
  - `ViewStats.Day` gains `hourly` counts (it still decodes stats saved before it existed), and stats are kept 60 days so a month can be compared with the one before.
- **App icon and mark ("Frame", chosen 2026-12-06):**
  - Crop marks around two rewind chevrons, in cream on the accent blue: you choose what's in the picture.
  - `scripts/make-app-icon.swift` draws the icon, and `Shared/BrandMark.swift` draws the same shapes for the onboarding welcome tile and the lock screen's icon.
  - The lock screen's button moved from the old teal to the accent blue.
- **No behaviour changes otherwise.** Every control calls the same model setters, so the PIN rules (ADR 0005) hold.

## Consequences
- **About 850 KB of fonts** in the app.
- **Screens the handoff didn't show** keep system controls on the new background and accent: the unlock times list, the time editor, the PIN screen and sign-in help.
- **"Busiest time"** appears only once posts have been recorded with hourly counts.
