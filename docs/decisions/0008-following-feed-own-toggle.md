# 0008: The Following feed gets its own toggle

**Status:** accepted (2026-11-28). Amends [0007](0007-following-feed.md).

## Context
In 0007 the redirect from `/` to `/?variant=following` was part of **Block suggested posts**, which is on by default. Instagram's Following feed seems to have no stories tray (reported on device, not yet confirmed). Route rules can't depend on other features, so anyone who kept Block suggested posts on lost stories even with **Hide stories** off, and had no setting to get them back.

## Decision
- The redirect moves to a new feature, **Open Following feed** (`followingFeed`, group content, on by default). Its rule is unchanged.
- **Block suggested posts** keeps only its DOM and network rules: it hides suggested posts on whatever feed is showing.
- Native needs no change: `RouteGuard.startPath` already picks the start page from any enabled redirect rule that matches the pack's `startPath`.
- Pack revision 25. No engine or schema change.

## Consequences
- People who want stories turn off Open Following feed and get the main feed with its stories tray. With Block suggested posts and Block Reels still on, that feed loads slowly (the problem 0007 solved). The toggle's description only mentions stories.
- Someone who had turned Block suggested posts off now gets the Following feed anyway, because the new toggle starts out on. They can turn it off.
- Still open: a way to see stories while staying on Following, for example letting `/` load as a stories-only page. That will be tried separately.
