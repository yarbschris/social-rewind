# 0009: The shield opens Social Rewind directly where iOS allows it

**Status:** accepted (2026-11-29). Confirmed on device (build 20261129.2148).

## Context
A shield can't link into an app. Its buttons answer with a `ShieldActionResponse`, and until recently the only answers were `none`, `close` and `defer`. So the shield's **Open in Social Rewind** button posted a local notification that the user then had to tap. That needs notification permission, and Focus modes can hold the notification back.

Apple's documentation now lists a fourth case, `openParentalControlsApp`: "An instruction for the system to open your parental controls app that is responsible for shielding the application or web browser." The docs don't say which iOS version added it. The iOS 26.2 SDK (Xcode 26.3, the newest that runs on the maintainer's macOS 15) has the symbol in the ManagedSettings binary but not in its Swift interface, so Swift can't name it. A developer on Apple's forums (October 2026) reports that `ShieldActionResponse(rawValue: 3)` works. Other apps, such as ScreenZen, appear to open their app from the shield.

## Decision
- The primary button answers `ShieldActionResponse(rawValue: 3)` when iOS knows that value. `init(rawValue:)` runs in the system framework, so older iOS returns nil. Once the project builds with an SDK that exposes the case, use the named case with `#available` instead.
- The response carries no context. So right before answering, the extension writes a `ShieldHandoff` (platform and time) to the App Group. When the app becomes active or launches, it reads and clears the handoff. If it's under 30 seconds old, the app opens that platform through the usual deep link, so the same checks apply: the platform must be available and onboarding finished.
- On iOS versions without the response, the extension posts the notification instead, as before. It first posted it as a backup every time, but on device the banner appeared although the app opened. It arrives while the shielded app is still on screen, so the app can't clear it in time.

## Consequences
- Where it works, one tap on the shield lands in the filtered browser.
- It relies on a raw value, not a named case, until a newer SDK. Apple documents the case, so this isn't private API. App Review hasn't seen it from us yet, though, and reverting is one line in `ShieldActionExtension.openApp`.
- Confirmed on device with `.individual` authorization: one tap opens Instagram's filtered browser whether Social Rewind was closed, open on Instagram, or open on another screen.
- Unverified: which iOS versions lack the response, where the notification route still applies.
