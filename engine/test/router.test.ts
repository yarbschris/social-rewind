import { compile } from "../src/core/compile";
import {
  allowForcedNavigation,
  evaluateRoute,
  installRouter,
  isSafePath,
  LOOP_LIMIT,
  LOOP_WINDOW_MS,
  resetLoopBreaker,
  type RouterHandle,
} from "../src/core/router";
import type { BridgeEvent } from "../src/core/types";
import { config, loadPack, settings } from "./helpers";

const normal = compile(config());
const withComments = compile(config({ settings: settings({ features: { hideComments: true, hideStories: true } }) }));
const dms = compile(config({ settings: settings({ mode: "dmsOnly" }) }));
const saved = compile(config({ settings: settings({ mode: "savedOnly" }), username: "alice" }));
const savedUnknown = compile(config({ settings: settings({ mode: "savedOnly" }) }));
const noFollowing = compile(config({ settings: settings({ features: { hideSuggested: false } }) }));
/** Where "/" goes while Block suggested posts is on (the default). */
const FOLLOWING = "/?variant=following";

describe("evaluateRoute (instagram)", () => {
  it.each([
    ["/direct/inbox/", "allow"],
    ["/alice/", "allow"],
    ["/p/ABC123/", "allow"],
    ["/explore/search/", "allow"],
  ])("normal mode allows %s", (path, action) => {
    expect(evaluateRoute(path, normal).action).toBe(action);
  });

  it("redirects the Reels tab home but lets a single (shared) reel open", () => {
    expect(evaluateRoute("/reels/", normal)).toMatchObject({ action: "redirect", to: FOLLOWING });
    expect(evaluateRoute("/reels/", noFollowing)).toMatchObject({ action: "redirect", to: "/" });
    expect(evaluateRoute("/reel/XYZ/", normal).action).toBe("allow");
    expect(evaluateRoute("/someone/reel/XYZ/", normal).action).toBe("allow");
  });

  it("keeps Explore reachable (for account search) but blocks tag and location grids", () => {
    expect(evaluateRoute("/explore/", normal).action).toBe("allow");
    expect(evaluateRoute("/explore/search/", normal).action).toBe("allow");
    expect(evaluateRoute("/explore/tags/cats/", normal)).toMatchObject({ action: "block" });
    expect(evaluateRoute("/explore/people/", normal)).toMatchObject({ action: "redirect", to: FOLLOWING });
  });

  it("uses capture groups in redirects", () => {
    expect(evaluateRoute("/stories/bob/123/", withComments)).toMatchObject({ action: "redirect", to: FOLLOWING });
    const r = compile(config());
    r.routes.unshift({ id: "t", pattern: /^\/x\/([^/]+)\//, action: "redirect", to: "/y/$1/" });
    expect(evaluateRoute("/x/abc/", r)).toMatchObject({ action: "redirect", to: "/y/abc/" });
  });

  it("blocks the comments page when comments are hidden", () => {
    expect(evaluateRoute("/p/ABC/comments/", withComments)).toMatchObject({ action: "block" });
    expect(evaluateRoute("/p/ABC/", withComments).action).toBe("allow");
  });

  it("always allows login and account routes, even in modes", () => {
    expect(evaluateRoute("/accounts/login/", dms).action).toBe("allow");
    expect(evaluateRoute("/challenge/xyz/", saved).action).toBe("allow");
  });

  it("DMs only: inbox and threads allowed, everything else goes to the inbox", () => {
    expect(evaluateRoute("/direct/inbox/", dms).action).toBe("allow");
    expect(evaluateRoute("/direct/t/123/", dms).action).toBe("allow");
    expect(evaluateRoute("/", dms)).toMatchObject({ action: "redirect", to: "/direct/inbox/" });
    expect(evaluateRoute("/alice/", dms)).toMatchObject({ action: "redirect", to: "/direct/inbox/" });
  });

  it("Saved only: saved collections and posts allowed", () => {
    expect(evaluateRoute("/alice/saved/", saved).action).toBe("allow");
    expect(evaluateRoute("/alice/saved/all-posts/", saved).action).toBe("allow");
    expect(evaluateRoute("/p/ABC/", saved).action).toBe("allow");
    expect(evaluateRoute("/", saved)).toMatchObject({ action: "redirect", to: "/alice/saved/" });
    expect(evaluateRoute("/direct/inbox/", saved)).toMatchObject({ action: "redirect", to: "/alice/saved/" });
  });

  it("Saved only: feature rules still apply inside the mode", () => {
    // Reels opened from saved remain blocked when blockReels is on.
    expect(evaluateRoute("/reels/", saved)).toMatchObject({ action: "redirect", to: "/alice/saved/" });
  });

  it("Saved only without a known username: stays on / until identity resolves", () => {
    expect(evaluateRoute("/", savedUnknown).action).toBe("allow");
    expect(evaluateRoute("/direct/inbox/", savedUnknown)).toMatchObject({ action: "redirect", to: "/" });
  });
});

describe("Following feed (Block suggested posts)", () => {
  it("sends the main feed to the Following feed, also on in-app navigation", () => {
    expect(evaluateRoute("/", normal)).toMatchObject({ action: "redirect", to: FOLLOWING, navigateInApp: true });
    expect(evaluateRoute("/", normal, "?variant=home")).toMatchObject({ action: "redirect", to: FOLLOWING });
  });

  it("leaves the Following and Favorites feeds alone", () => {
    expect(evaluateRoute("/", normal, "?variant=following").action).toBe("allow");
    expect(evaluateRoute("/", normal, "?variant=favorites").action).toBe("allow");
    expect(evaluateRoute("/", normal, "?x=1&variant=following").action).toBe("allow");
  });

  it("is off with the filter, and modes still win", () => {
    expect(evaluateRoute("/", noFollowing).action).toBe("allow");
    expect(evaluateRoute("/", dms)).toMatchObject({ action: "redirect", to: "/direct/inbox/", byMode: true });
  });

  it("doesn't redirect away from a mode's home: the Stories view keeps the main feed", () => {
    const stories = compile(config({ settings: settings({ mode: "storiesOnly" }) }));
    expect(evaluateRoute("/", stories).action).toBe("allow");
    expect(evaluateRoute("/", stories, "?variant=home").action).toBe("allow");
    expect(evaluateRoute("/stories/alice/123/", stories).action).toBe("allow");
    // Not a lock: a profile opened from a story is allowed (native then ends the view)...
    expect(evaluateRoute("/alice/", stories).action).toBe("allow");
    expect(evaluateRoute("/p/ABC/", stories).action).toBe("allow");
    // ...and the saved settings still apply: Reels go home, which stays the Stories view.
    expect(evaluateRoute("/reels/", stories)).toMatchObject({ action: "redirect", to: "/", byMode: false });
  });

  it("drops a rule whose search pattern doesn't compile", () => {
    const errors: string[] = [];
    const pack = loadPack("instagram");
    pack.features.hideSuggested!.rules.routes![0]!.search = "(";
    const r = compile(config({}, pack), (m) => errors.push(m));
    expect(evaluateRoute("/", r).action).toBe("allow");
    expect(errors.some((e) => e.includes("invalid regex"))).toBe(true);
  });

  it("stops following a redirect chain that loops", () => {
    const r = compile(config({ settings: settings({ features: { hideSuggested: false } }) }));
    r.routes.unshift(
      { id: "a", pattern: /^\/a\/$/, action: "redirect", to: "/b/" },
      { id: "b", pattern: /^\/b\/$/, action: "redirect", to: "/a/" },
    );
    expect(evaluateRoute("/a/", r).action).toBe("redirect");
  });
});

describe("evaluateRoute: anchoring and safety", () => {
  it("doesn't catch profiles whose names start with blocked words", () => {
    expect(evaluateRoute("/reelsfan/", normal).action).toBe("allow");
    expect(evaluateRoute("/reel/", normal).action).toBe("allow"); // a profile named "reel"
    expect(evaluateRoute("/storiesbyme/", withComments).action).toBe("allow");
    expect(evaluateRoute("/two_factorx/", dms).action).not.toBe("allow");
  });

  it("allows site interstitials even inside modes", () => {
    expect(evaluateRoute("/consent/", dms).action).toBe("allow");
    expect(evaluateRoute("/terms/unblock/", saved).action).toBe("allow");
  });

  it("percent-encodes capture groups so they can't build a new host", () => {
    const r = compile(config());
    r.routes.unshift({ id: "t", pattern: /^\/x\/([^/]+)\//, action: "redirect", to: "/y/$1/" });
    expect(evaluateRoute("/x/a%2F%2Fevil/", r)).toMatchObject({ to: "/y/a%252F%252Fevil/" });
  });

  it("refuses redirect targets that would leave the origin", () => {
    const evil = compile(config());
    evil.routes.unshift({ id: "evil", pattern: /^\/x/, action: "redirect", to: "//evil.example/" });
    expect(evaluateRoute("/x/", evil)).toMatchObject({ action: "block", reason: "evil:unsafe-target" });
  });

  it.each(["//evil.example", "/\\evil.example", "/a\\b", "https://evil.example/", "/ok/../x\u0000"])("isSafePath rejects %j", (p) => {
    expect(isSafePath(p)).toBe(false);
  });

  it.each(["/", "/direct/inbox/", "/alice/saved/", "/p/ABC/?x=1"])("isSafePath accepts %j", (p) => {
    expect(isSafePath(p)).toBe(true);
  });
});

describe("loop breaker", () => {
  beforeEach(() => resetLoopBreaker());

  it(`allows ${LOOP_LIMIT} forced navigations per window, then refuses`, () => {
    const t = 1_000_000;
    for (let i = 0; i < LOOP_LIMIT; i++) expect(allowForcedNavigation(t + i)).toBe(true);
    expect(allowForcedNavigation(t + 10)).toBe(false);
    expect(allowForcedNavigation(t + LOOP_WINDOW_MS + 100)).toBe(true);
  });

  it("persists across reloads via sessionStorage", () => {
    const t = 2_000_000;
    for (let i = 0; i < LOOP_LIMIT; i++) allowForcedNavigation(t + i);
    expect(JSON.parse(sessionStorage.getItem("socialRewind.forcedNavs")!)).toHaveLength(LOOP_LIMIT);
  });
});

describe("installRouter", () => {
  let handle: RouterHandle | null = null;
  let navs: string[];
  let events: BridgeEvent[];

  const install = (rules = normal) => {
    navs = [];
    events = [];
    handle = installRouter(() => rules, {
      onPathChange: () => {},
      report: (e) => events.push(e),
      replace: (h) => navs.push(h),
    });
  };

  beforeEach(() => {
    resetLoopBreaker();
    history.replaceState(null, "", FOLLOWING);
  });
  afterEach(() => {
    handle?.uninstall();
    handle = null;
  });

  it("in-app navigation to a redirected page is inert (no reload)", () => {
    install(withComments);
    history.pushState(null, "", "/explore/tags/cats/");
    history.pushState(null, "", "/p/ABC/comments/");
    expect(navs).toEqual([]);
    expect(location.pathname).toBe("/");
    expect(events.map((e) => e.type)).toEqual(["routeBlocked", "routeBlocked"]);
  });

  it("pushState to a blocked route is swallowed and reported", () => {
    install();
    history.pushState(null, "", "/explore/tags/cats/");
    expect(location.pathname).toBe("/");
    expect(navs).toEqual([]);
    expect(events[0]).toMatchObject({ type: "routeBlocked", path: "/explore/tags/cats/" });
  });

  it("Saved posts only opens saved reels too, not just posts", () => {
    const savedMe = compile(config({ settings: settings({ mode: "savedOnly" }), username: "me" }));
    for (const p of ["/me/saved/", "/me/saved/all-posts/", "/p/ABC/", "/reel/XYZ/"]) expect(evaluateRoute(p, savedMe).action).toBe("allow");
    for (const p of ["/someone/", "/reels/", "/"]) expect(evaluateRoute(p, savedMe)).toMatchObject({ action: "redirect", to: "/me/saved/" });
  });

  it("DMs only lets a shared post or reel open, but nothing around it", () => {
    for (const p of ["/p/ABC/", "/someone/p/ABC/", "/reel/XYZ/"]) expect(evaluateRoute(p, dms).action).toBe("allow");
    for (const p of ["/someone/", "/p/ABC/liked_by/", "/explore/", "/"]) expect(evaluateRoute(p, dms).action).toBe("redirect");
  });

  it("pushState out of a mode reloads to the mode home (the site may render it anyway)", () => {
    history.replaceState(null, "", "/direct/inbox/");
    install(dms);
    history.pushState(null, "", "/");
    expect(location.pathname).toBe("/direct/inbox/");
    expect(navs).toEqual(["https://www.instagram.com/direct/inbox/"]);
    expect(events[0]).toMatchObject({ type: "routeBlocked", path: "/", reason: "mode:dmsOnly", redirectedTo: "/direct/inbox/" });
  });

  describe("leaving a mode back to where you came from", () => {
    let backs: number;
    const installBack = () => {
      navs = [];
      events = [];
      backs = 0;
      handle = installRouter(() => dms, {
        onPathChange: () => {},
        report: (e) => events.push(e),
        replace: (h) => navs.push(h),
        back: () => {
          backs++;
          history.replaceState(null, "", "/direct/inbox/"); // what the site's router does on popstate
        },
        backTimeoutMs: 10,
      });
    };
    const tap = (href: string) => {
      const a = document.createElement("a");
      a.href = href;
      document.body.appendChild(a);
      a.dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true, button: 0 }));
      a.remove();
    };

    it("steps back to the inbox without a reload when you came from it", async () => {
      history.replaceState(null, "", "/direct/inbox/");
      installBack();
      history.pushState(null, "", "/direct/t/1/");
      tap("/someone/");
      await new Promise((r) => setTimeout(r, 30));
      expect(backs).toBe(1);
      expect(navs).toEqual([]);
    });

    it("reloads to the inbox when you didn't come from it", () => {
      history.replaceState(null, "", "/direct/t/1/");
      installBack();
      tap("/someone/");
      expect(backs).toBe(0);
      expect(navs).toEqual(["https://www.instagram.com/direct/inbox/"]);
    });

    it("reloads if stepping back doesn't land", async () => {
      history.replaceState(null, "", "/direct/inbox/");
      navs = [];
      events = [];
      handle = installRouter(() => dms, { onPathChange: () => {}, report: () => {}, replace: (h) => navs.push(h), back: () => {}, backTimeoutMs: 10 });
      history.pushState(null, "", "/direct/t/1/");
      tap("/someone/");
      await new Promise((r) => setTimeout(r, 30));
      expect(navs).toEqual(["https://www.instagram.com/direct/inbox/"]);
    });
  });

  it("taps on links out of a mode go to the mode home", () => {
    history.replaceState(null, "", "/direct/inbox/");
    install(dms);
    const a = document.createElement("a");
    a.href = "/alice/";
    document.body.appendChild(a);
    const ev = new MouseEvent("click", { bubbles: true, cancelable: true, button: 0 });
    a.dispatchEvent(ev);
    expect(ev.defaultPrevented).toBe(true);
    expect(navs).toEqual(["https://www.instagram.com/direct/inbox/"]);
    a.remove();
  });

  it("allowed pushState goes through", () => {
    install();
    history.pushState(null, "", "/direct/inbox/");
    expect(location.pathname).toBe("/direct/inbox/");
  });

  it("taps on filtered links are inert", () => {
    install();
    const a = document.createElement("a");
    a.href = "/reels/";
    document.body.appendChild(a);
    const ev = new MouseEvent("click", { bubbles: true, cancelable: true, button: 0 });
    a.dispatchEvent(ev);
    expect(ev.defaultPrevented).toBe(true);
    expect(navs).toEqual([]);
    a.remove();
  });

  it("loading a filtered page directly redirects with replace", () => {
    history.replaceState(null, "", "/reels/");
    install();
    expect(navs).toEqual(["https://www.instagram.com/?variant=following"]);
  });

  describe("the Home button with the Following feed", () => {
    let backs: number;
    const installHome = () => {
      navs = [];
      events = [];
      backs = 0;
      handle = installRouter(() => normal, {
        onPathChange: () => {},
        report: (e) => events.push(e),
        replace: (h) => navs.push(h),
        back: () => {
          backs++;
          history.replaceState(null, "", FOLLOWING);
        },
        backTimeoutMs: 10,
      });
    };
    const tap = (href: string) => {
      const a = document.createElement("a");
      a.href = href;
      document.body.appendChild(a);
      const ev = new MouseEvent("click", { bubbles: true, cancelable: true, button: 0 });
      a.dispatchEvent(ev);
      a.remove();
      return ev;
    };

    it("opening the main feed directly loads the Following feed", () => {
      history.replaceState(null, "", "/");
      installHome();
      expect(navs).toEqual(["https://www.instagram.com/?variant=following"]);
      expect(events).toEqual([]); // not shown as "Blocked by your settings"
    });

    it("steps back to Following when you came from it", async () => {
      installHome();
      history.pushState(null, "", "/someone/");
      history.pushState(null, "", "/");
      await new Promise((r) => setTimeout(r, 30));
      expect(backs).toBe(1);
      expect(navs).toEqual([]);
      expect(events).toEqual([]);
    });

    it("loads Following when you didn't come from it", () => {
      history.replaceState(null, "", "/someone/");
      installHome();
      tap("/");
      expect(backs).toBe(0);
      expect(navs).toEqual(["https://www.instagram.com/?variant=following"]);
      expect(events).toEqual([]);
    });

    it("a link to / tapped on the Following feed is left to the site (the logo opens the feed menu)", () => {
      installHome();
      const ev = tap("/");
      expect(ev.defaultPrevented).toBe(false);
      expect(navs).toEqual([]);
      expect(backs).toBe(0);
      expect(events).toEqual([]);
    });

    it("a Home pushState on the Following feed reloads it (the site may already be showing the main feed)", () => {
      installHome();
      history.pushState(null, "", "/");
      expect(location.search).toBe("?variant=following");
      expect(navs).toEqual(["https://www.instagram.com/?variant=following"]);
      expect(events).toEqual([]);
    });

    it("other blocked pages are still reported", () => {
      installHome();
      history.pushState(null, "", "/reels/");
      expect(events[0]).toMatchObject({ type: "routeBlocked", path: "/reels/", redirectedTo: FOLLOWING });
    });

    it("switching between Following and Favorites goes through", () => {
      installHome();
      history.pushState(null, "", "/?variant=favorites");
      expect(location.search).toBe("?variant=favorites");
      expect(navs).toEqual([]);
    });
  });

  it("stops forcing navigation when it detects a loop", () => {
    history.replaceState(null, "", "/reels/");
    install();
    for (let i = 0; i < LOOP_LIMIT + 2; i++) handle!.check();
    expect(navs).toHaveLength(LOOP_LIMIT);
    expect(events.some((e) => e.type === "error" && /loop/.test(e.message))).toBe(true);
  });
});
