# 0008: A Stories view for the Following feed

**Status:** accepted (2026-11-29). Amends [0007](0007-following-feed.md).

## Context
Since [0007](0007-following-feed.md), Block suggested posts sends `/` to Instagram's Following feed. Following has no stories tray (seen on device), so stories disappeared even with Hide stories off. The main feed is the only place with the tray, and without suggested posts it's barely usable: it trickles in one post at a time.

## Decision
- The pack declares a **transient mode**, `storiesOnly` ("Stories"): home `/`, only `/stories/` allowed, and Hide feed's rules (posts hidden, stories row kept). A transient mode is never a saved setting, and the settings picker doesn't list it. The browser's top bar offers it as a button while `offerWhen` holds: normal mode, Block suggested posts on, Hide stories off.
- **Stories** loads `/` in that mode. **Feed** leaves it and loads the usual start page (Following). A mode's `leaveOn` lists pages that also end it: picking Following or Favorites from Instagram's own menu inside the view makes native leave the mode and load that page with the saved settings. It isn't cleared when the browser closes (the page is kept, ADR 0006), so it lasts until Feed is tapped, a saved setting changes, or the settings stop offering it.
- Engine 5: a feature never redirects away from the active mode's home. Without this rule, `/` would bounce to Following inside the mode. No existing mode's home matches a feature redirect, so DMs only and Saved posts only behave as before.
- Native keeps the transient mode in memory (`AppModel.transientModes`) and builds the engine config and `RouteGuard` from the saved settings with that mode swapped in. URLs carry no marker, because whether Instagram keeps an unknown query through its own navigation can't be checked here.
- Schema: modes gain `transient`, `offerWhen` (`on` and `off` feature IDs) and `leaveOn` (path and query regexes). The fields are declarative and native-only. Pack revision 26, `minEngineVersion` 5.

## Consequences
- It's never looser than the saved settings. A mode only narrows navigation, and every enabled feature still applies on top of it. So the top-bar button doesn't conflict with "filters only change from Home".
- The default experience keeps the Following feed, and stories are one tap away.
- Inside the view, Instagram's Home button and logo land on `/`, so they stay in the Stories view. Leaving takes the native **Feed** button. The logo's Following/Favorites menu leaves the view (`leaveOn`).
- New machinery (transient modes, engine 5) for one platform feature.
- The Following redirect stays part of Block suggested posts, so the main feed with suggested posts hidden isn't on offer. That's deliberate: without suggested posts it's barely usable.

## Rejected alternative
A separate **Open Following feed** toggle (PR #30, closed). On device, turning it off brought back the main feed's stories, but also its one-post-at-a-time trickle. So it was a choice between stories and a usable feed, not a fix.
