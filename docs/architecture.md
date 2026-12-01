# Architecture

```
┌──────────────── Social Rewind (SwiftUI app) ────────────────┐
│ Onboarding · Platform settings · Stats                       │
│                                                              │
│ PlatformBrowser (one WKWebView per platform, kept alive)     │
│  ├─ WKWebsiteDataStore(forIdentifier:)   isolated cookies    │
│  ├─ WKContentRuleList                    native blocking     │
│  ├─ NavigationPolicy                     host allowlist      │
│  ├─ WKUserScript @ documentStart, page world: router+network │
│  ├─ WKUserScript @ documentStart, "SocialRewind" world:      │
│  │     CSS/DOM filter, counter, identity, bridge             │
│  │     (config passed to both by closure)                    │
│  ├─ URL observer (KVO)                   route backstop      │
│  └─ Native chrome: post counter, scroll reminders, grayscale │
│                                                              │
│ App Group storage: settings, app tokens, local stats         │
└──────────────────────────────────────────────────────────────┘
 Extensions: ShieldConfiguration · ShieldAction · DeviceActivityMonitor
```

## Locking the native app

- The user authorizes with `AuthorizationCenter.shared.requestAuthorization(for: .individual)`.
- During onboarding the user picks each platform's app in `FamilyActivityPicker`. The tokens we get back are opaque (we can't see bundle IDs), so we store `platform → ApplicationToken` based on the step the user was on.
- `ManagedSettingsStore().shield.applications` holds every token of a platform the user has locked.
- **ShieldConfiguration** extension: a custom shield screen ("Open with Social Rewind").
- **ShieldAction** extension: where iOS supports it, the primary button answers `openParentalControlsApp`, which opens our app directly. A `ShieldHandoff` in the App Group tells the app which platform. On iOS versions without that response, it posts a local notification that deep-links to `socialrewind://open/<platform>` instead. See [ADR 0009](decisions/0009-shield-opens-the-app.md). *(Spike 0.4 verifies this.)*
- **DeviceActivityMonitor**: wakes at the start and end of each Social Rewind activity and re-evaluates the shield. `LockPolicy` (RewindCore) is the only thing that decides what's shielded, and `ShieldState.apply` the only thing that writes it, for both the app and the extension ([ADR 0010](decisions/0010-one-lock-policy.md)).
- **App Shortcuts** (in the app target, not an extension): `OpenPlatformIntent` opens the same deep link, so users can put a platform on the Home Screen through the Shortcuts app or open it with Siri. Notifications and intents both go through `DeepLinkRouter`. See [ADR 0007](decisions/0007-home-screen-shortcuts-via-app-intents.md).

## Filter engine (`engine/`)

Two bundles, both injected at document start (see [ADR 0004](decisions/0004-two-content-worlds.md)):

- **Page world** (`social-rewind-page.js`): has to share the site's JS globals in order to wrap `history`, `fetch` and `XMLHttpRequest` before the site's code runs. It contains no bridge and defines no globals. Instagram's scripts can tamper with it, but only to weaken their own filtering.
- **Isolated world** (`social-rewind-isolated.js`, `WKContentWorld` "SocialRewind"): CSS/DOM filtering, the counter, identity and the bridge. Page scripts can't see it, and the message handler is registered only in this world.

The two worlds share only the DOM. The page bundle writes `html[data-sr-path]` (for route-scoped CSS) and `html[data-sr-event]` (route-blocked and error events, which the isolated bundle sanitizes and forwards).

Native wraps each bundle as `(function(){ const __SR_CONFIG__ = {...}; <bundle> })()`, so the config (settings, rule pack, username) is never a global the page can read.

| Layer | Module | World | Purpose |
|---|---|---|---|
| Router guard | `core/router.ts` | page | Wraps `pushState`/`replaceState`, listens for `popstate`/clicks, and enforces route rules and mode allowlists. In-app navigation to a filtered page is **inert** (nothing happens), because redirecting would force a full reload. Only page loads, back/forward, any way out of a mode (`pushState`/`replaceState` or a link tap), and redirects marked `navigateInApp` redirect. Route rules may also test the query (`search`, engine 4), and a redirect to a page that is itself redirected goes straight to the end of the chain. A feature never redirects away from the active mode's home, and a transient mode doesn't lock (engine 5). The site can render a page even when its URL change is swallowed (Instagram's inbox back button does), a mode is a lock, and its home is where "back" should land (a DM thread's back button links to a profile). Redirect targets must be same-origin. A sessionStorage loop breaker stops enforcing after 3 forced navigations in 10s. |
| Network filter | `core/network.ts` | page | Wraps `fetch`/XHR and drops JSON array items matching predicates. Large integers are preserved exactly. A streamed XHR read mid-flight is never filtered. Unverified rules only run with `experimental`. |
| DOM filter | `core/dom.ts` | isolated | Injected CSS (one rule per selector), plus a `MutationObserver` for `hideClosest`, `hideIfText` (one text walk per container), `hideAllButFirst` and `hideBranch` (engine 3: a whole list next to something to keep, such as the feed beside the stories row). Rules may be scoped to a route (`when`). Feed rules **collapse** (0px but still in the layout, videos paused) instead of `display: none`, because the site loads more only when its last items scroll into view. |
| Counter | `core/counter.ts` | isolated | Counts each unique post once it has been ≥50% visible for 1s, and each single post, reel or story page (`counter.routes`, e.g. a post opened from DMs or Saved, or each story as it advances) the user stays on for 1s. Both use the post's ID, so a post is counted once. Always runs; `postCounter` only controls whether native shows it. |
| Bridge | `core/bridge.ts` | isolated | Sends `ready`, `postViewed`, `routeBlocked`, `ruleHit` (debug), `identity` and `error` to native. **Native treats all of these as untrusted.** |

**Route enforcement in JS is best-effort.** Native observes `webView.url`, which updates on `pushState`, and is the authoritative backstop, with its own loop breaker. Each platform's web view is kept between opens (ADR 0006); settings changed while it was closed reload it on the next open. Settings changes that affect routes or network filtering reload the web view. CSS/DOM-only changes are pushed live into the isolated world.

## Rule packs (`rules/`)

Rule packs are declarative JSON, validated by `rules/schema/rule-pack.schema.json`. Each pack has a `version` and a `minEngineVersion`. A refreshed pack is used only if it parses, passes validation, has a compatible `minEngineVersion` and a newer `version` than the bundled one. Otherwise the app keeps using the bundled pack.

A mode may be `transient` (engine 5): it's never a saved setting, and the browser's top bar offers it as a button while its `offerWhen` holds. Unlike saved modes, it isn't a lock: going to a page outside it or to one of its `leaveOn` pages ends it, and so does a saved setting changing. It lasts across closing and reopening the browser. Instagram's Stories view is one ([ADR 0008](decisions/0008-stories-view.md)).

What a pack **can't** do, and where that is enforced:

| Guarantee | Schema (CI) | Engine | Native |
|---|---|---|---|
| No scripts and no host fields | ✅ (`additionalProperties: false`) | n/a: only known fields are read | ✅ Codable decode ignores unknown fields; the host allowlist is hardcoded |
| Redirect targets and mode homes are same-origin paths | ✅ pattern | ✅ `isSafePath` + URL origin check, `$n` percent-encoded | ✅ `RulePackSelector` (tested) |
| Invalid regexes or selectors can't break the engine | n/a | ✅ dropped and reported | n/a |
| Size caps (pack size, selector count, regex length) | n/a | n/a | ✅ `RulePackSelector` (tested) |

What a pack **can** still do: hide any element or drop any post that matches its selectors or predicates. A compromised repository could therefore censor content inside a platform, but it couldn't exfiltrate data or load other sites. **Refreshed packs must be ed25519-signed before rule refresh ships in a release** (see roadmap).

## Swift layout

- `ios/Packages/RewindCore`: pure Swift with no UIKit or FamilyControls. Settings model, rule-pack decoding and version checks, host allowlist, and the builder for the injected config script. Unit-tested with `swift test`.
- `ios/SocialRewind`: the SwiftUI app. Glue code around WebKit, FamilyControls and ManagedSettings.
- `ios/Extensions/*`: the Screen Time extensions, which share settings through the App Group `group.app.socialrewind`.
