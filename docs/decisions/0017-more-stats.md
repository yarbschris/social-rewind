# 0017: More stats: time spent, When you scroll, post mode

**Status:** accepted (2026-12-06). The maintainer approved the layout on a design canvas (layout A).

## Decision
- **Posts viewed / Time spent.** One switch at the top of Stats changes the Today card, the tiles and the daily chart between posts and minutes. `StatsSummary` now works on a `DailySeries` (posts from `ViewStats`, minutes from `BrowserUsage`), so both get the same average, change, streak and lightest/heaviest days.
- **Keep time for 60 days.** `BrowserUsage` (the browser and post mode) is pruned at 60 days instead of 7, like post counts, so a month can be compared with the one before.
- **Posts a minute.** Today's posts over today's minutes, in the Today card.
- **When you scroll.** `WeekdayHeatmap` sums the hourly post counts over the last 28 days by weekday and two-hour slot. It shows after a week of hourly history, and rows follow the calendar's first weekday.
- **Post mode history.** Minutes per day in the real app against the current daily allowance (old allowances aren't recorded). It shows when post mode is on, or was used in the range, and only in builds with Screen Time.

## Not now
- **"Kept out" (blocked visits).** Built from the engine's `routeBlocked` events, then dropped before release. The filter already hides the links to blocked pages (the Reels tab, story rings, comment links, search post links), so the counts would almost always be zero.
- **Counting hidden posts and ads.** Most are removed in the page-world bundle, which has no bridge, so counts from the DOM rules alone would mislead. See the roadmap.
