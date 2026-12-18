# Instagram on-device spike checklist

## Confirmed so far (Safari lab, iOS Simulator Safari, 2026-11-24)
- ✅ **Injected `<style>` is not blocked by Instagram's CSP.** The lab reported "style sheet applied: yes".
- ✅ **Filtered taps reloaded the page** when they redirected (comments, search). Fixed: in-app navigation to filtered pages is now inert.
- ✅ **The search tab goes to `/explore/`.** Kept reachable for account search, with post tiles hidden.
- ✅ **Swiping on from a reel shared in DMs shows further reels, each one matched by `blockReels`.** Decision: a shared reel may open, but you can't scroll on to more (`hideAllButFirst` on reel routes). Still to verify: the path when a shared reel opens, and the reel container markup.
- ✅ **"Suggested for you" always sat inside an `article`** (3 of 3 on Home), and `hideSuggested.dom0` caught each one. The separate carousel rule matched nothing, so it was removed.
- ✅ Post counter counts on Home (7 posts). `a[href="/"]`, `/explore/`, `/reels/` and `/direct/inbox/` each appear once (the nav bar).
- ✅ **Ads:** `blockAds.dom0` catches real ads (user confirmed).
- ✅ **Feed reels:** caught by `blockReels.dom0`.
- ✅ **Identity:** rev 5 nav-scoped detection works.
- ✅ **Nav icons and action buttons** are `svg[role="img"][aria-label="…"]` → `span` → `div` → `div[role="button"]` (Home, Explore, Reels, Messages, Like…).
- ✅ The XHR "access control checks" errors are Instagram's own, logged during reload before our snippet runs.
- ✅ **Comment buttons (rev 7, confirmed hidden; Like and Share stay):** rev 6's nesting guess matched nothing; only the bare `svg[aria-label="Comment"]` matched (9 in the reel viewer), and an svg can't show a debug label. Rev 7 walks up from the icon to the nearest `[role="button"]` (`hideComments.dom0`). Needs re-checking: the labelled box should be icon-sized. The count next to it stayed. The action bar is one `div` of 8 children, each button in a `span`/`div` followed by its count as a `span[role="button"]` (like, comment, a third button that is probably Repost, share). Rev 18 hides the count after the comment button's `span`. Confirmed live: the comment count is gone, and the other counts stay.
- ✅ **Shared reel viewer (from DMs):** opens as an overlay; the URL stays on the thread and nothing is pushed (no `routeBlocked`). No `article`s. Each reel is a `div[role="group"]` containing its `video` and two `/reels/audio/<id>/` links. The opened reel and a 9-slot list of more reels are siblings under one wrapper. Rev 8 (`blockReels.dom2`, engine 2 `branch`) hides that whole list on `/direct/` paths. Confirmed in hide mode: the opened reel plays and swiping goes nowhere.
- ✅ **Stories tray (rev 7, 1 match on Home):** no `/stories/` links. Bubbles are `div[role="button"][aria-label^="Story by"]`, all direct children of one tray `div` under `main`. Rev 7 hides a div with a story button as its 2nd child (so a single story ring on a post avatar is skipped). English-only label; needs a locale-free signal before localization. Should match exactly 1 on Home. Rev 16: the tray left a gap at the top of Home, because its five single-child wrapper divs keep their height. New `hideClosest` option `withWrappers` hides the outermost of them. Confirmed on the live site: the gap is gone.
- ❌ **Identity:** not detected with `[role=navigation]`. Rev 5 searches inside the nav bar (the common ancestor of the Home and Inbox links). Needs re-checking.

Run on a physical iPhone with a development build. Turn on **Settings → Developer → Filter debug overlay** so hidden elements are outlined instead of removed.

## 0.2 Web view basics
- [ ] Log in at instagram.com inside the app. Kill the app, relaunch: still logged in?
- [ ] 2FA / "suspicious login" challenge flow completes.
- [ ] Home feed, profile, a post, saved posts (`/<you>/saved/`), DMs inbox and a thread all load.
- [ ] Do any "Open in app" banners or universal links try to launch the native app?

## 0.3 Network layer
With **Developer → Experimental network filtering** on, connect Safari Web Inspector (Mac Safari → Develop → your iPhone → Social Rewind):
- [ ] Network tab: which requests carry feed items? (URL path, method, content-type, streamed or not)
- [ ] Is the first feed page server-rendered in the HTML instead of fetched?
- [ ] Save 1–2 responses to `engine/test/fixtures/instagram/raw/` (gitignored). Note where ads, suggested posts and reels sit in the JSON (key names only) in `instagram-network.md`.

## 0.6 Feature presence on mobile web
For each one, note the selector/label you'd use, or "not present on mobile web":
- [ ] Reels tab and reels in the feed
- [ ] Explore grid and search results
- [ ] Stories tray and story viewer
- [ ] Comments link and composer
- [ ] "Sponsored" label
- [ ] "Suggested for you" posts and the suggested-accounts carousel
- [ ] Reposts label
- [x] AI label: the live wording is **"AI content"**, a text node in a `button` inside the post `article` (3 of 3). Rev 19 adds it next to "AI info" and "Made with AI". Confirmed live: AI-labeled posts are hidden.
- [ ] Story ads
- [ ] Navigation bar profile link (used to detect the username for Saved-only mode)

- ✅ **Saved reels** (rev 14, confirmed: Saved posts only works, saved reels open): Saved posts only now lets `/reel/` open (a saved reel used to reload to the saved page). The reel-viewer rule (`blockReels.dom2`) also covers `/reel/` pages, assuming they use the same viewer markup as DMs. Check that swiping past a saved reel goes nowhere.

## Requested next
- ✅ **Suggested accounts** (rev 9, confirmed gone; `hideSuggestedAccounts`, its own toggle): the block's "See all" link goes to `/explore/people/` (now redirected home). Rule: the grandparent of that link (header row plus card carousel). The 20 "Suggested for you" text nodes found were all in feed reels, already hidden. Check that `hideSuggestedAccounts.css0` is exactly 1 per block and the whole carousel goes.
- ✅ **Notes tray in DMs** (rev 10 confirmed: row and arrows gone; rev 9, `hideNotes`, off by default): a `ul` of `li > div[role="button"]` bubbles; the user's own is labelled "Your note". Confirmed hidden (rev 9), but its scroll arrows (`button[aria-label="Next"]`, then a left one) are siblings of the list's `div[role="presentation"]` wrapper and stayed. Rev 10 hides the div holding both, keeping the `ul` rule as a fallback for rows too short to need arrows. English-only, and it won't fire if the user's own bubble is missing. Rev 17: `withWrappers` now works on every DOM rule type, and the notes rules use it, so the empty band where the row sat closes up. Confirmed live.

- ✅ **DMs only mode** (rev 11–12): opens on the inbox. Mobile web DMs have no bottom bar, just a back button. In rev 10 that button escaped the mode: it pushed `/`, the router swallowed the push (`routeBlocked`, `mode:dmsOnly`), and Instagram rendered Home anyway. Rev 11 reloads to the mode home when a push leaves a mode, and hides the inbox's back button. The shared-reel scroll block also works in this mode. Confirmed: the inbox back button is gone, and a thread's back button links to the other person's profile, which the mode blocked, leaving you stuck in the thread. Rev 12 engine: any way out of a mode, link taps included, now reloads to the mode home. PR #6: when you came from the inbox, it steps back with no reload. Confirmed live. Rev 12 lets shared posts and reels (`/p/`, `/<user>/p/`, `/reel/`) open in this mode, but not their author's profile. Confirmed: a shared post opens as an overlay on the thread, like reels (the path stays `/direct/t/<id>/`, there's no `main` and no `article`), with nothing below it to scroll to. The `/p/` and `/reel/` allowance covers loading one directly. Note that a forced reload drops the lab snippet; the app re-injects on every load.

## Screen Time controls (plan: docs/plans/screen-time-controls.md; ADRs 0010–0014)
Screen Time doesn't work in the Simulator, so all of these need the phone.

**Lock policy and sign-in (ADR 0010)**
- [ ] The sign-in unlock still unlocks the app, re-locks it on returning to Social Rewind, and re-locks it after 16 minutes with Social Rewind killed.

**Unlock times (ADR 0011)**
- [ ] A window starting in 15 minutes unlocks the app on time with Social Rewind closed, and locks it again at its end.
- [ ] A weekday-only window runs only on those days.
- [ ] A window across midnight starts and ends on the right days.
- [ ] Home says "App locked · opens …" and "App open until …".
- [ ] The shield adds "The app itself opens …", and that text updates after the time passes, not only when the shield first appears.
- [ ] Find the real activity limit (how many windows × weekdays save without an error).

**Post mode (ADR 0012)**
- [x] Off by default. Turning it on, or choosing a longer limit, asks for the PIN; turning it off or shortening it doesn't. Confirmed on device (2026-12-02).
- [x] Home → *Use the Instagram app for 15 min*: the 10-second countdown runs; Cancel and leaving the app both stop it; at 0 it unlocks and opens Instagram. Confirmed on device (2026-12-02).
- [x] Shield secondary button reads "Use Instagram for 15 min" and opens the countdown. With post mode off it reads "Close". Confirmed on device (2026-12-02).
- [x] A 15-minute session re-locks at 15 minutes with Social Rewind closed. "1 minute left" and "locked again" notifications arrive. Confirmed on device (2026-12-02): Instagram locked again with Social Rewind closed, and the "1 minute left" notification arrived. "Locked again" not reported yet.
- [x] **A 5-minute session:** does it re-lock at 5 minutes (the interval that starts in the past works) or only at 16 (the backup)? **At 5 minutes**, confirmed on device (2026-12-02): Screen Time accepts an interval that starts in the past.
- [x] Returning to Social Rewind doesn't end a session; *Lock it now* does. Confirmed on device (2026-12-02). Bug seen: **Lock now** only appeared after up to a minute, and the bar lagged, because Home judged state by its last once-a-minute refresh. Fixed (Home now refreshes every 5 s and uses the real time); check again.
- [ ] A session at 23:55 crosses midnight and still re-locks.
- [ ] **Daily allowance:** off by default. Setting one is free; raising or removing it asks for the PIN. With 30 min and 20 used, a 15-minute session runs 10 minutes (the countdown, the lock screen's button and Home all say 10). Once it's used up, the lock screen's button reads "Close", and Home's Post mode is greyed out with "Post mode used up for today". It resets at midnight.

**Redesign (ADR 0016)**
- [ ] Space Grotesk titles and big numbers, Inter everywhere else (not the system font). Looks right in light and dark mode.
- [ ] Tabs: Home | Stats | Sleep | Settings in the custom bar; tap or swipe; the short indicator slides with the page and stays inside the bar both ways.
- [ ] Instagram settings (the filters button on Home) covers the tabs; swiping back from the left edge returns to Home without paging.
- [ ] Home: today's count, "fewer/more than usual", and the sparkline match Stats. The Instagram card's pill matches the lock state (locked, opens at…, open until…, sleep).
- [ ] Stats: Week/Month, the chart's dashed average, today in blue, the tiles, lightest/heaviest. "Busiest time" appears once a day has posts recorded after this build.
- [ ] Settings tab: PIN, Notifications (opens iOS Settings), rule updates. Each platform's rules version still shows in its settings.
- [ ] Onboarding (delete and reinstall): dark screens, progress segments, white button; the app picker is readable on the dark card.
- [ ] The new app icon ("Frame") on the Home Screen; the same mark on the onboarding welcome tile and as the lock screen's icon, whose button is now blue with white text.
- [ ] VoiceOver reads the tab bar, the cards and the chart sensibly; large text doesn't clip the cards.
- [ ] On every tab, the title clears the Dynamic Island and the last card scrolls clear of the tab bar.
- [ ] Onboarding in light mode: the status bar (clock, battery) is white on the dark screen.

**Home card (since the redesign, ADR 0016)**
- [ ] The Instagram card: filters button (top right) opens its settings; **Open Instagram**; under it the post mode button: "Post mode · 15 min" starts the countdown, **Lock now** during a session (with the progress box: "6 of 15 min used · locks 3:42"), greyed out during sleep or once the allowance is used up, and **Set up post mode** while it's off.
- [ ] "Post mode used today" (settings), the allowance line on Home, and Stats add up finished and running sessions, including one ended early.

**Websites in Safari (ADR 0015)**
- [ ] With instagram.com picked under Websites, Safari shows the Social Rewind shield, and its primary button opens Instagram in Social Rewind.
- [ ] Instagram in Social Rewind still loads.
- [ ] instagram.com in Safari opens during an unlock time and during post mode, and is blocked again after; sleep mode blocks it.
- [ ] Removing instagram.com from the selection unblocks Safari.

**Daily limits (ADR 0013)**
- [ ] The minute warning, then *Daily limit reached*; reopening stays blocked; media stops. It opens again after midnight.
- [ ] Time keeps counting across quick close/reopen cycles (Stats shows the minutes).

**Sleep mode (ADR 0014)**
- [ ] At the start time, the apps lock (even one with its lock off) with Social Rewind closed, and unlock at the end.
- [ ] It overrides an unlock window and a running post-mode session. The shield says "Sleep mode until …" and offers no post mode.
- [ ] Sign-in help during sleep says the app can't be unlocked, instead of unlocking it.
- [ ] The filtered browser shows *Sleep mode*.

## More stats (ADR 0017)
- [ ] The Posts viewed / Time spent switch changes the Today card, tiles and chart, and stays put after leaving the tab.
- [ ] Time spent: today's minutes match "Today: N min here" under By platform. The last 7 days of time show straight away.
- [ ] Today card: "Over N min of scrolling · about X posts a minute" looks right after a visit.
- [ ] When you scroll: shows "N of 7 days so far" until a week of history, then the grid. The busiest slot reads sensibly.
- [ ] Post mode card: shows with post mode on; bars match the minutes used; the dashed line sits at the allowance.
- [ ] Dark mode and the largest text size don't clip anything.

## Focus schedules (ADR 0018)
- [ ] After updating, the Focus tab shows a "Sleep" schedule matching the old sleep mode, on or off as it was.
- [ ] A Mon–Fri schedule locks on a weekday and not on Saturday, now that it uses one daily Screen Time activity.
- [ ] An overnight schedule (Sleep) locks at its start and unlocks at its end with Social Rewind closed.
- [ ] Extra apps: pick an app and a category for Work. Both are locked during Work, and both lock screens say "Locked by Work".
- [ ] "Take a break" from the lock screen opens Social Rewind and asks for the PIN, for an extra app, a category app and Instagram.
- [ ] A break opens the filtered view and the extra apps; the Instagram app and post mode stay locked.
- [ ] With Social Rewind closed, the extra apps lock again when the break ends, and the "1 minute left" and "Break over" notifications arrive.
- [ ] "End break now" locks everything again at once.
- [x] **instagram.com in Safari during a break** (build 20261218.1942): the stale "Take a break" now opens Instagram in Social Rewind without the PIN. The Instagram app's lock screen switched to "On a break", but Safari's didn't, even in a new tab; it only updated after quitting Safari. So the website now has one focus layout that reads true either way.
- [ ] instagram.com during Work shows "Work until 5:00 PM. The website stays locked until then. During a break, Instagram opens in Social Rewind…" with Close and "Open in Social Rewind". Not on a break, "Open in Social Rewind" asks for the PIN, then opens Instagram; on a break it opens Instagram straight away.
- [ ] "Take a break" from Instagram's lock screen (app or website) opens Instagram in Social Rewind once the PIN is entered.
- [ ] Turning off, shortening or deleting a schedule, or removing its apps, asks for the PIN; adding or lengthening doesn't.
- [ ] The lock screen's text updates when a schedule starts (or note how stale it can be).

## Open questions from the engine review (verify, don't assume)
Each of these came from a reviewer's memory of Instagram, so it's as unverified as the original rules.
- [x] **Swallowed `pushState`:** it does happen. The DM inbox back button pushes `/` and Instagram renders Home even when the push is swallowed. Reel taps from DMs push nothing, and comment and Reels taps rendered nothing. Modes now reload on a swallowed push. Normal-mode filters are still inert, so watch for other buttons that render anyway.
- [x] **Feed stops loading (blank screen) after a while of scrolling.** Cause confirmed: Instagram loads more when its last posts come into view, and display:none posts never do. In one report, 4 of the last 8 posts were hidden, all 0px tall and above the viewport, and the lab's `collapse()` brought loading back. Rev 13: feed rules use `collapse` (0px, kept in the layout, videos paused). The reels after a shared reel are still removed, since loading should stop there. Confirmed live: the feed keeps loading, the counter only counts visible posts, and the shared-reel scroll block still holds.
- [ ] **Posts opened from DMs didn't count** (reported from the TestFlight build). Rev 20 also counts single post and reel pages (`/p/<id>/`, `/reel/<id>/`, optionally after a username) after 1s. Still unverified: whether a reel opened from DMs changes the URL at all. Earlier lab output showed it playing in an overlay at `/direct/t/<id>/`. If it doesn't count, run `SocialRewindLab.posts()` on it.
- [x] **Stories count as posts viewed** (rev 22). Each story page (`/stories/<user>/<media id>/`) counts after 1s. Unverified: whether the URL changes for each item as a story advances, and whether a highlight's URL changes per item (if not, a whole highlight counts once). Confirmed on device (2026-12-02): the URL changes as a story advances, so each item counts, and the counter goes up once per story item, several per person. Still unverified: highlights.
- [x] **Profile highlights leave a gap when stories are hidden.** Rev 21 hides the highlights strip (the `ul` holding the `/stories/highlights/` links, plus its single-child wrappers). This is unverified: it assumes the strip is a `ul` of links, as it is on desktop web. If the circles still show, or the gap stays, run `SocialRewindLab.tree('a[href^="/stories/highlights/"]', 6, 4)` on a profile. Confirmed on device (2026-12-02): the highlights strip is hidden.
- [x] **Hide feed and runaway pagination:** seen on device (TestFlight): with only the posts hidden, Instagram loaded and flickered endlessly, most likely because the slot that loads more stayed in view. Fixed in rev 23, confirmed on device (build 20261127.0356). Rev 23 (`hideFeed.dom0`, engine 3 `hideBranch`) hides the whole feed column on Home, loading slot included, and keeps the stories row. To check: the feed stops loading and nothing flickers; the stories row still shows (with Hide stories off); the top bar's Messages and notifications icons are still there. In the lab, `hideFeed.dom0` should match exactly 1 element. If loading continues, run `SocialRewindLab.inspectSelector("[data-sr-hidden=\"hideFeed.dom0\"]")` on Home to see where the loading slot sits relative to that element.
- [x] **Stories tray markup:** buttons, not links (see above).
- [ ] **Suggested-accounts carousel:** does the `main div:has(> div > a[href^="/explore/people/"])` rule hide the whole carousel or only its header?
- [ ] **"Ad" false positives:** do comment previews or captions ever render "Ad" or "Sponsored" as a standalone text node inside an `article`? If so, scope the rule with `within: "header"`, using whatever the real header element is.
- [ ] **Posts after "You're all caught up":** do they carry a per-post "Suggested" label at all?
- [ ] **Following feed** (rev 24, engine 4). Seen on device: the main feed is mostly suggested posts and reels, so with them hidden it trickled one post at a time. No "You're all caught up" message appeared. `/?variant=following` exists on mobile web and scrolls smoothly in Social Rewind. With Block suggested posts on, Social Rewind opens on it, `/` redirects to it (`hideSuggested.route0`), and the Home button goes back to it: one step back if you came from it, otherwise a reload. Confirmed on device (build 20261127.0613): opens on Following, Home from a profile returns there, three quick Home taps stay on Following. But the Following/Favorites menu (the Instagram logo, probably a link to `/`) stopped opening, because the router swallowed taps on links to `/`. Since then, on Following a tap on a link to `/` is left to the site; if Instagram then navigates to `/` (`pushState`), Following reloads, and three quick taps would trip the loop breaker. These redirects aren't shown as "Blocked by your settings". To check again: the logo opens the Following/Favorites menu and Favorites works; three quick Home taps on Following still end on Following; Hide feed still hides it. Unverified: signed out, the first load is `/?variant=following`; if Instagram rewrites that to `/` while showing the login form, each rewrite forces a reload until the loop breaker pauses. Check at the next sign-in test.
- [ ] **Stories view** (rev 27, engine 5, ADR 0008). With Block suggested posts on and Hide stories off, the top bar shows **Stories**: it loads the main feed (`/`) with its posts hidden and only the stories row left (`mode:storiesOnly`). Stories open and advance. It isn't a lock: any other page ends it and loads with the saved settings. **Feed** loads the Following feed again. Confirmed on device: Following has no stories row (build 20261128.2100); the Stories view shows the tray without flickering or loading more (20261129.1910); picking Following from Instagram's logo menu inside it first showed no posts and left the button on Feed, and since rev 26 (`leaveOn`) it shows Following and flips the button back to Stories (20261129.2033). Opening someone's profile from their story bounced back to the view (20261129.2033); since rev 27 it opens the profile and ends the view, confirmed on device (20261129.2148). Still to check: a story's close button returns to the Stories view; Instagram's Home button stays there; Favorites from the logo menu leaves it too; quick Stories/Feed taps don't trip the loop breaker; changing a setting ends the view; the hidden feed doesn't keep fetching pages (Safari Web Inspector, Network tab).
- [ ] **"reposted" label:** is it a standalone text node?
- [ ] **Identity detection:** does the profile-picture alt text vary by locale? Is there a locale-free signal?
- [ ] **`/explore/search/`:** is it a real standalone route on mobile web?
- [ ] **`product_type: "clips"`:** is it only on Reels, or also on saved and profile videos?
- [x] **Grayscale:** `filter: grayscale(1)` on `<html>` is fine in WebKit (iOS Simulator Safari). Fixed bars stay put, scrolling is smooth, feed and DM videos play, and DMs, posts and menus are all gray. No need to do it natively.
