# Roadmap

Legend: ✅ done · 🚧 in progress · ⬜ not started · ❓ needs a decision or verification on a real device

## Phase 0: Spikes (verify on a real device)
- ⬜ 0.1 Request the Family Controls (Distribution) entitlement from Apple. *Owner action, can take weeks.*
- ❓ 0.2 Instagram mobile web in `WKWebView`: login persists across launches; feed, DMs, stories and saved posts all work.
- ❓ 0.3 Network filter: confirm feed data comes through `fetch`/XHR JSON we can rewrite, and record the real response shapes (scrubbed) in `docs/spikes/instagram-network.md`. Also check whether the first feed page arrives server-rendered in the HTML.
- ✅ 0.4 Shield → app handoff: `openParentalControlsApp` opens the app on the right platform, confirmed on device (ADR 0009). Unverified fallback: the notification → `socialrewind://` deep link on iOS versions without that response.
- ✅ 0.5 Blocking instagram.com (picked under Websites in the app picker) blocks it in Safari but not in Social Rewind's own `WKWebView` (2026-12-01, ADR 0015). Other browsers still open it. The system-wide web content filter (`webContent.blockedByFilter`) wasn't tried.
- ❓ 0.6 Which Instagram features appear on mobile web at all: reposts, AI info labels, story ads.
- ❓ 0.7 Home Screen shortcut (ADR 0007): the settings steps work, and the shortcut opens the filtered view directly. Also try a "When Instagram is opened" personal automation as a way around the notification step.

## Phase 1: Instagram MVP
- ✅ Repository, license, docs
- ✅ Filter engine core: router guard, DOM filter, network filter, counter, bridge (85 unit tests)
- ✅ Two-world split (page / isolated), config by closure, untrusted bridge (ADR 0004)
- ✅ Native URL-observer route backstop, with loop breaker (unit-tested in RewindCore; not yet run on a device)
- 🚧 Instagram rule pack v0 (selectors **unverified** until spikes 0.2/0.3)
- ✅ RewindCore Swift package: settings, rule packs, allowlist, config builder, route guard (38 tests)
- 🚧 iOS app shell: onboarding, settings, browser, grayscale, counter UI, scroll reminders (written; not yet compiled with Xcode)
- 🚧 Screen Time extensions: shield UI, shield action
- ⬜ App icon and visual design

## Phase 2: Robustness
- ⬜ Filter debug overlay (outline hidden elements and show which rule matched)
- ⬜ Scrubbed fixture capture tool, plus Playwright WebKit tests against fixtures
- 🚧 Optional rule refresh (fetch, validate, version-gate, fall back). Native validation (same-origin targets, size caps) is done.
- ⬜ **ed25519-signed rule packs. Required before rule refresh ships in a release.**
- ⬜ Hard features: story ads, reposts, AI-labeled posts
- ⬜ Localized text matches (non-English UI), and locale-independent identity detection
- ⬜ Network rules scoped per GraphQL query (`x-fb-friendly-name` / `fb_api_req_friendly_name`), so non-feed calls are never buffered
- ⬜ Android: equivalent of content-world isolation

## Phase 3: More platforms (rough order of feasibility)
Reddit → X → LinkedIn → Facebook → Snapchat (web is chat-only; may not work in a mobile web view) → YouTube (Google blocks sign-in inside embedded web views) → TikTok (the web app is mostly the feed we'd be removing)

## Phase 4: Android
No Screen Time equivalent. Options are an AccessibilityService (strict Google Play policy) or UsageStats plus an overlay. The engine and rule packs carry over unchanged.

## Later features
**Painless sign-in** (next): sign in before locking, a coach for each kind of Meta login check, a code-based backup method, and session health. See [plans/painless-sign-in.md](plans/painless-sign-in.md).

**Screen Time controls** (🚧 built in PRs #35–#39; needs the device checks in `docs/spikes/instagram-checklist.md`): native apps locked by default with unlock windows, post mode (a timed unlock of the real app), sleep mode (now focus schedules, ADR 0018) and daily time limits. See [plans/screen-time-controls.md](plans/screen-time-controls.md).

**More stats** (🚧 built, ADR 0017): a Posts viewed / Time spent switch, minutes per day (kept 60 days), posts a minute, "When you scroll" (weekday × time) and post mode history.

Idea: **count hidden posts and ads** ("31 suggested posts and 4 ads hidden"). It isn't simple:
- The filter only reports a hidden element (`ruleHit`) in debug builds, one message per element, and a re-rendered post would count again.
- Most ads, suggested posts and Reels are removed from the network response by the page-world bundle, which has no bridge by design. So counting only what the DOM rules hide would undercount badly.
- It needs a way to tally removals in both worlds and send them in batches, without giving the page world a channel to native.
- A simpler "Kept out" stat (blocked visits from `routeBlocked`) was built and dropped (ADR 0017): the filter already hides the links to blocked pages, so it almost never counted anything.

**Focus schedules** (🚧 built, ADR 0018): any number of schedules, such as Work (Mon–Fri 9–5) and Sleep, replacing sleep mode. Each one locks the platforms plus any extra apps, categories or websites picked for it. A PIN gives a 15-minute break. See [plans/focus-schedules.md](plans/focus-schedules.md). Later: let the iPhone's own Focus turn a schedule on.

Idea: **Threads support** (threads.com) as its own platform, instead of only hiding Instagram's link to it.

**Block the platforms' websites in Safari** (🚧 built, ADR 0015). Websites picked with the app (instagram.com) are shielded under the same rules as the app. That covers unlock times, post mode and focus schedules. On device this blocks Safari and leaves Social Rewind's own web view alone.
- **Other browsers aren't covered, on purpose for now.** Someone regulating their own use could as easily delete Social Rewind as install another browser. Revisit with family mode.
- An in-app browser for external links stays optional.

Idea (low demand, maybe): a **text-only mode** that hides images and video.

Idea: a **conversation feed**. Scroll through the posts and reels shared in one DM thread, from both people, as a feed (TikTok has this). Build it only from what the thread page already shows, on-device. Don't call Instagram's private APIs or store anything. Legal and App Review notes are in the PR or issue that picks this up.

Idea: **family mode**. A parent installs Social Rewind, pairs it with their child's copy, and manages the child's settings from their own phone. Feasible without a server of our own:
- **Authorization:** on the child's phone, Screen Time's child authorization (`AuthorizationCenter.requestAuthorization(for: .child)`) runs through Family Sharing. A parent then has to approve removing the app or revoking access, which is far stronger than the settings PIN.
- **Transport:** CloudKit sharing (`CKShare`) between the parent's and the child's Apple Accounts. The child's copy subscribes and applies the settings, filters, limits and shields itself, because a parent's device can't shield apps on another phone directly. The data sits in Apple's iCloud, never on a server of ours.
- **Constraint change:** this is new network traffic. CLAUDE.md allows only the platforms' hosts and the opt-in rule refresh, so family mode needs an explicit decision (an ADR), has to stay opt-in, and must sync settings only, never what the child views.
- **Low-tech version today:** a parent sets the settings PIN on the child's phone.
- **Other browsers:** a website block only covers Safari, so a child could open instagram.com in Chrome or another browser. Family mode has to close that gap. Options:
  - the system-wide web content filter (`webContent.blockedByFilter`), first checking that it spares Social Rewind's own web view;
  - locking other browser apps;
  - Screen Time's own rule against installing apps.
