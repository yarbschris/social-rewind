# 0009: A Stories view for the Following feed

**Status:** proposed (2026-11-28). Not yet tried on device. An alternative to ADR 0008 (PR #30), which gives the Following redirect its own toggle instead.

## Context
Since [0007](0007-following-feed.md), Block suggested posts sends `/` to Instagram's Following feed. Following seems to have no stories tray (reported on device, not yet confirmed), so stories disappeared even with Hide stories off. The main feed is the only place with the tray. Without the redirect, though, the main feed trickles in one post at a time.

## Decision
- The pack declares a **transient mode**, `storiesOnly` ("Stories"): home `/`, only `/stories/` allowed, and Hide feed's rules (posts hidden, stories row kept). A transient mode is never a saved setting, and the settings picker doesn't list it. The browser's top bar offers it as a button while `offerWhen` holds: normal mode, Block suggested posts on, Hide stories off.
- **Stories** loads `/` in that mode. **Feed** leaves it and loads the usual start page (Following). A mode's `leaveOn` lists pages that also end it: picking Following or Favorites from Instagram's own menu inside the view (seen on device: Following showed no posts and the button stayed on Feed) makes native leave the mode and load that page with the saved settings. It isn't cleared when the browser closes (the page is kept, ADR 0006), so it lasts until Feed is tapped, a saved setting changes, or the settings stop offering it.
- Engine 5: a feature never redirects away from the active mode's home. Without this rule, `/` would bounce to Following inside the mode. No existing mode's home matches a feature redirect, so DMs only and Saved posts only behave as before.
- Native keeps the transient mode in memory (`AppModel.transientModes`) and builds the engine config and `RouteGuard` from the saved settings with that mode swapped in. URLs carry no marker, because whether Instagram keeps an unknown query through its own navigation can't be checked here.
- Schema: modes gain `transient`, `offerWhen` (`on` and `off` feature IDs) and `leaveOn` (path and query regexes). The fields are declarative and native-only. Pack revision 26, `minEngineVersion` 5.

## Consequences
- It's never looser than the saved settings. A mode only narrows navigation, and every enabled feature still applies on top of it. So the top-bar button doesn't conflict with "filters only change from Home".
- The default experience keeps the Following feed, and stories are one tap away.
- Inside the view, Instagram's Home button and logo land on `/`, so they stay in the Stories view. Leaving takes the native **Feed** button. The logo's Following/Favorites menu leaves the view (`leaveOn`).
- New machinery (transient modes, engine 5) for one platform feature. 0008 needs none of it.
- Collides with 0008 (PR #30) on the pack revision and on where the Following redirect lives (`offerWhen.on` names `hideSuggested`; with 0008 it would be `followingFeed`). Merge one or the other, or rebase this onto 0008.
