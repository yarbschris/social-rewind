# Social Rewind for iOS

SwiftUI app, three Screen Time extensions, and `RewindCore`, a pure-Swift package holding the testable logic.

```
ios/
  project.yml                 XcodeGen spec (source of truth; .xcodeproj is generated and gitignored)
  Config/                     Base.xcconfig + your Local.xcconfig (team ID, bundle prefix)
  Packages/RewindCore/        Rule packs, settings, host allowlist, engine config, bridge events, stats
  Shared/                     App Group storage, compiled into the app and every extension
  SocialRewind/               The app: onboarding, home, settings, filtered browser, stats
  Extensions/
    ShieldConfiguration/      Custom shield screen ("Locked by Social Rewind")
    ShieldAction/             Shield buttons; posts the "open in Social Rewind" notification
    DeviceActivityMonitor/    Stub for sleep mode and time limits
```

## Build

Requirements: macOS, Xcode 26 (or the current release), XcodeGen, Node 22+ and pnpm, and an iPhone on iOS 17+. Screen Time shielding doesn't work in the Simulator.

```sh
brew install xcodegen pnpm
cp ios/Config/Local.xcconfig.example ios/Config/Local.xcconfig   # set DEVELOPMENT_TEAM
cd ios && xcodegen generate && open SocialRewind.xcodeproj
```

Every app build runs `scripts/build-engine-for-ios.sh` first. It builds `engine/` and copies `social-rewind-page.js`, `social-rewind-isolated.js` and `rules/*.json` into `SocialRewind.app/Generated/`. If any of them is missing, **the build fails**: the app must never show a platform without its filters.

Logic tests (no Xcode needed):

```sh
cd ios/Packages/RewindCore && swift test
```

### Family Controls entitlement

All four targets use `com.apple.developer.family-controls`. Development builds on your own device work once the capability is enabled for your team. **TestFlight and App Store builds need Apple to approve the distribution entitlement.** Request it early at developer.apple.com → Account → Family Controls (Distribution), once for each bundle ID: the app and all three extensions.

### TestFlight

```sh
scripts/testflight.sh              # full app: archive, verify, upload to App Store Connect
scripts/testflight.sh --no-upload  # archive, verify, export the .ipa only
scripts/testflight.sh --preview    # the preview without Screen Time (below)
```

The script needs your Apple ID signed in to Xcode and an App Store Connect record for the bundle ID. It numbers each build by UTC timestamp. Before exporting, it checks the archived app itself:
- the app and all three extensions carry Family Controls and the App Group;
- each one has its privacy manifest, which lives in `ios/Shared/`;
- the filters and the icon are bundled.

**Preview without Screen Time.** Teams without the Family Controls distribution entitlement, such as forks before Apple approves them, can upload `--preview`. `project-preview.yml` includes `project.yml` and changes three things:
- it leaves out the three extensions;
- it drops `family-controls` from the app's entitlements;
- it sets `SR_NO_SCREEN_TIME`, so `BuildFeatures.screenTime` is false.

That turns off onboarding's Screen Time steps, the Locked apps screen, and every `ManagedSettingsStore` call. The filtered browser is unchanged.

The app icon is drawn by `scripts/make-app-icon.swift`. To change it, edit that script and rerun it rather than replacing the PNG by hand.

If `app.socialrewind` isn't registered to your team, set `SR_BUNDLE_PREFIX` in `Local.xcconfig`. The App Group (`group.<prefix>`) follows it automatically, and the code reads it from Info.plist.

## How a session works

1. The user opens Instagram and sees the shield. Tapping **Open in Social Rewind** makes the ShieldAction extension record a `ShieldHandoff` and ask the system to open Social Rewind (`openParentalControlsApp`, where iOS supports it), which then opens Instagram. It also posts a notification that opens `socialrewind://open/instagram`, which is the only route on older iOS. The app removes that notification when the handoff arrives ([ADR 0009](../docs/decisions/0009-shield-opens-the-app.md)). A Home Screen shortcut, Siri or Spotlight runs `OpenPlatformIntent` instead, which opens the same link ([ADR 0007](../docs/decisions/0007-home-screen-shortcuts-via-app-intents.md)).
2. `PlatformBrowserView` creates a `WKWebView` with:
   - a persistent, per-platform `WKWebsiteDataStore(forIdentifier:)`;
   - **two** document-start user scripts, each wrapped as `(function(){"use strict";const __SR_CONFIG__ = {...};<bundle>})();` by `EngineConfigBuilder.wrap`, so there's no global for the page to read:
     - `social-rewind-page.js` in the `.page` world (history + fetch/XHR patches);
     - `social-rewind-isolated.js` in `WKContentWorld.world(name: "SocialRewind")` (CSS/DOM filter, counter, bridge);
   - the `socialRewind` message handler, registered **only in the isolated world**.
3. The page stays covered until the engine sends `ready`. If that takes more than 10 seconds or the engine reports an error, the user sees "Filters didn't load / Retry". This fails closed.
4. Bridge messages are untrusted. They're accepted only from the main frame, the isolated world and an allowed https origin. They're validated (`BridgeEvent.validated()`: username regex, length caps), `postViewed` is rate-limited to 5 per second, and the content is used only for counters, stats and the username.
5. Native route backstop: KVO on `webView.url` (which updates on pushState) runs `RouteGuard`, covering mode allowlists, `alwaysAllowRoutes` and "block" rules. A disallowed path loads the mode's home or `/`. More than 3 forced navigations in 10 seconds turns enforcement off for the session and logs it.
6. `HostPolicy` (hardcoded, and never set by rule packs) allows only the platform's own hosts. Only a real link tap (`.linkActivated`) on an off-allowlist host opens the default browser. Every other off-allowlist navigation, and `instagram://` and other app schemes, is cancelled.
7. Settings changes: grayscale and the post counter update live through `window.SocialRewind?.update(...)` in the isolated world. Anything else, including a new or edited username, installs new scripts and **reloads**, so the page-world bundle gets the new closure config.
8. "Saved posts only" needs the account handle (`/{username}/saved/`). Settings show a username field validated with the same regex, and the engine can also report it.
9. Refreshed rule packs must pass `RulePackSelector`: schema, platform, engine version, a higher revision, same-origin paths for `to`, `home` and `startPath`, under 256 KB, at most 500 selectors, and no regex longer than 300 characters.

## Verified vs. unverified

| | Status |
|---|---|
| RewindCore logic | ✅ `swift test`, 38 tests |
| Syntax of all app and extension files | ✅ `swiftc -parse` |
| Type-check of all 15 app and Shared files (Swift 6 mode) | ✅ against the **Mac Catalyst** SDK (UIKit, SwiftUI, WebKit), with stand-in `FamilyControls`/`ManagedSettings` modules. Real Screen Time signatures weren't checked, and Catalyst availability is close to iOS but not identical. A negative control confirmed the check catches errors. |
| The three extensions | ⚠️ parse only: ManagedSettingsUI and DeviceActivity aren't in the Catalyst SDK |
| Shield → app handoff (direct open, or notification → deep link) | ❓ roadmap spike 0.4 |
| `UNUserNotificationCenterDelegate` in `AppDelegate` | ❓ completion-handler versions since the first device build crashed on a notification tap with the async ones (cause unconfirmed) |
| Whether shielding the web domain also blocks our WKWebView | ❓ spike 0.5, so web domains aren't shielded yet |
