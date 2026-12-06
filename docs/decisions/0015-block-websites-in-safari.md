# 0015: Block the platforms' websites in Safari, under the same rules as the app

**Status:** accepted (2026-12-01).

## Context
A locked Instagram app still leaves instagram.com open in Safari, either from a link or typed in. The roadmap's open question (spike 0.5) was whether a Screen Time website block would also block Social Rewind's own web view, which loads the same site.

On device, the maintainer picked instagram.com under Websites in Social Rewind's app picker. Instagram was then blocked in Safari but still loaded inside Social Rewind, and other browsers could still open it. At the time the code didn't shield websites (`ShieldState.apply` only set `shield.applications`), so it's unclear what applied that block. This change makes the block deliberate and puts it under our rules.

## Decision
- **Shield the websites picked with each platform's app** (`selection.webDomainTokens`) in `ShieldState.apply`, through `shield.webDomains`. They follow `LockPolicy` exactly like the app: unlock times and post mode open them, sleep mode closes them.
- **The website's shield has the same buttons as the app's.** The primary button opens the platform in Social Rewind; the secondary button starts post mode where it can.
- **The picker still requires the app.** The onboarding text and Settings suggest also picking instagram.com under Websites.
- **Other browsers aren't covered, on purpose.** Social Rewind is for people regulating their own use. Someone who installs another browser to get around it could as easily delete Social Rewind. Revisit with family mode (roadmap), where a child shouldn't be able to do either.

## Consequences
- Safari is covered whenever the user picks the website. Users who don't pick it get the old behaviour.
- **Needs checking on a device:**
  - that the explicit `shield.webDomains` behaves as the earlier observation did;
  - that the shield's buttons work from Safari.

  See the checklist.
