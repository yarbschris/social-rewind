/**
 * Contract between the native shell (iOS/Android), the rule packs in /rules,
 * and the engine. Mirror any change here in:
 *   - rules/schema/rule-pack.schema.json
 *   - ios/Packages/RewindCore/Sources/RewindCore/{RulePack,PlatformSettings,BridgeEvent}.swift
 */

/** Bump when the engine gains a capability that rule packs may depend on. */
export const ENGINE_VERSION = 5;

export type FeatureId = string;
export type ModeId = string; // "normal" | keys of RulePack.modes

// ---------------------------------------------------------------------------
// Settings (owned by native, passed in config)
// ---------------------------------------------------------------------------

export interface PlatformSettings {
  /** "normal" or a key of RulePack.modes, e.g. "dmsOnly", "savedOnly". */
  mode: ModeId;
  /** Feature toggles keyed by RulePack.features keys. Missing → feature default. */
  features: Record<FeatureId, boolean>;
  grayscale: boolean;
  postCounter: boolean;
}

export interface EngineConfig {
  platform: string;
  /** Hostnames the engine may act on (from native's hardcoded allowlist). Elsewhere it stays inert. */
  hosts?: string[];
  settings: PlatformSettings;
  rules: RulePack;
  /** Known account handle (for templated mode homes such as "/{username}/saved/"). */
  username?: string;
  /** Outline hidden elements instead of hiding them; emit ruleHit events. */
  debug?: boolean;
  /** Apply rules marked `verified: false` for network filtering. */
  experimental?: boolean;
}

// ---------------------------------------------------------------------------
// Rule packs (declarative data; may be refreshed from GitHub; never code)
// ---------------------------------------------------------------------------

export interface RulePack {
  schemaVersion: 1;
  platform: string;
  /** Monotonic integer; higher wins when choosing bundled vs refreshed. */
  revision: number;
  minEngineVersion: number;
  startPath: string;
  /** Routes that are always reachable (login, 2FA, account recovery). Regex on pathname. */
  alwaysAllowRoutes?: string[];
  features: Record<FeatureId, FeatureDef>;
  modes?: Record<ModeId, ModeDef>;
  counter?: CounterDef;
  identity?: IdentityDef;
}

export type FeatureGroup = "content" | "ads";

export interface FeatureDef {
  title: string;
  description?: string;
  group: FeatureGroup;
  default: boolean;
  /** false → shown as "coming soon" and never applied. Default true. */
  available?: boolean;
  rules: RuleSet;
}

export interface RuleSet {
  /** Selectors hidden with `display:none !important`. Engine sets html[data-sr-path] for route scoping. */
  css?: string[];
  dom?: DomRule[];
  routes?: RouteRule[];
  network?: NetworkRule[];
}

export type DomRule = HideClosestRule | HideIfTextRule | HideAllButFirstRule | HideBranchRule;

/**
 * Every DOM rule may carry `when`: a selector tested against <html>. The rule
 * applies only while it matches, e.g. `html[data-sr-path^="/reel/"]` to scope a
 * rule to a route. Elements a rule hid are shown again once `when` stops matching.
 */
interface Conditional {
  when?: string;
  /**
   * Hide by collapsing to zero height instead of `display: none`. Use it for feed
   * items: the site loads more when its last items scroll into view, and
   * display:none items never do, so the feed stalls (blank screen). Don't use it
   * where you want loading to stop, such as the reels after a shared one.
   */
  collapse?: boolean;
  /**
   * Also hide the wrappers around the target: climb while the parent has no other
   * element child, and hide the outermost. Use it when the wrappers keep their
   * height and leave a gap (Instagram's stories row, the DM notes row).
   */
  withWrappers?: boolean;
}

/** Find `match`, hide its nearest ancestor matching `closest`. */
export interface HideClosestRule extends Conditional {
  type: "hideClosest";
  match: string;
  closest: string;
}

/** Hide `container` elements containing a text node whose trimmed value equals one of `text`. */
export interface HideIfTextRule extends Conditional {
  type: "hideIfText";
  container: string;
  text: string[];
  /** "exact" (default): whole text node equals. "prefix": text node starts with. */
  match?: "exact" | "prefix";
  /** Only consider text inside descendants of the container matching this selector (e.g. "header"). */
  within?: string;
}

/** Hide every element matching `selector` except the first in document order (e.g. "one reel, no scrolling on"). */
export interface HideAllButFirstRule extends Conditional {
  type: "hideAllButFirst";
  selector: string;
  /**
   * Hide more than the match itself: for each later match, hide its largest
   * ancestor that doesn't contain the first match (engine 2+). Used when the
   * extra items sit in a separate list next to the first one, so the whole list
   * goes, including whatever loads more when scrolled into view.
   */
  branch?: boolean;
}

/**
 * For each `match`, hide its largest ancestor inside the nearest `within` that contains no `keep`
 * element (engine 3+). Used to hide a whole list, including whatever loads more when scrolled
 * into view, while keeping a neighbour such as the stories row. Without a `keep` on the page,
 * the branch is the child of `within` that holds the match.
 */
export interface HideBranchRule extends Conditional {
  type: "hideBranch";
  match: string;
  within: string;
  keep?: string;
}

export interface RouteRule {
  /** Regex tested against location.pathname. */
  pattern: string;
  /**
   * Regex tested against location.search ("" when there is none, else starting with "?").
   * When set, the rule applies only if both match (engine 4+).
   */
  search?: string;
  action: "block" | "redirect";
  /** Redirect target path, optionally with a query. May use $1.. capture groups. */
  to?: string;
  /**
   * Also follow this redirect when the site navigates in-app, instead of staying put
   * (engine 4+). Like a mode's way out: step back if the target is the previous page,
   * else load it. Use it where staying put would strand the user, e.g. the Home button.
   */
  navigateInApp?: boolean;
}

export interface NetworkRule {
  /** Regex tested against the absolute request URL. */
  url: string;
  /** Remove array elements (objects) matching this predicate, anywhere in the JSON. */
  removeWhere: Predicate;
  /** Network rules are dangerous when wrong (they remove real content). Unverified → experimental only. */
  verified?: boolean;
}

export type Predicate =
  | { anyOf: Predicate[] }
  | { allOf: Predicate[] }
  | { not: Predicate }
  | FieldPredicate;

export interface FieldPredicate {
  /** Dot path inside the candidate object, e.g. "node.product_type". */
  path: string;
  exists?: boolean;
  equals?: string | number | boolean | null;
  in?: Array<string | number | boolean | null>;
}

export interface ModeDef {
  title: string;
  description?: string;
  /** Path to land on; may contain "{username}". */
  home: string;
  /** Regex list on pathname; anything else redirects to home. Home itself is always allowed. */
  allowRoutes: string[];
  rules?: RuleSet;
  /** Engine 5: never a saved setting; native offers it as a button. Native-only. */
  transient?: boolean;
  /** Engine 5, native-only: offer a transient mode only while these features are on/off. */
  offerWhen?: { on?: string[]; off?: string[] };
  /** Native-only: pages that end a transient mode (pathname regex, optional query regex). */
  leaveOn?: { pattern: string; search?: string }[];
}

export interface CounterDef {
  /** Selector for one countable post. */
  item: string;
  /** How to derive a stable key for de-duplication. */
  key: { selector: string; attr: string; pattern?: string };
  /**
   * Regexes on the pathname of single-post pages. Staying on a matching page for `minVisibleMs`
   * counts it, keyed by the first capture group, which must match the `key.pattern` capture so
   * the same post isn't counted twice.
   */
  routes?: string[];
  minVisibleRatio?: number; // default 0.5
  minVisibleMs?: number; // default 1000
}

export interface IdentityDef {
  /**
   * Optional anchors (selectors). When given, the search is limited to their lowest
   * common ancestor, e.g. the nav bar containing both the Home and Inbox links.
   */
  scope?: string[];
  /** Candidate elements; the first whose attribute matches `pattern` wins. */
  selector: string;
  attr: string;
  /** Regex with one capture group for the username. */
  pattern: string;
}

// ---------------------------------------------------------------------------
// Events to native (webkit.messageHandlers.socialRewind in the isolated world / SocialRewindAndroid).
// Native must treat these as untrusted input.
// ---------------------------------------------------------------------------

export type BridgeEvent =
  | { type: "ready"; engineVersion: number; rulesRevision: number }
  | { type: "postViewed"; key: string; sessionCount: number }
  | { type: "routeBlocked"; path: string; reason: string; redirectedTo?: string }
  | { type: "ruleHit"; ruleId: string }
  | { type: "identity"; username: string }
  | { type: "error"; message: string };
