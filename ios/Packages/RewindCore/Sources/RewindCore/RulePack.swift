import Foundation

public enum EngineInfo {
    /// Mirror of `ENGINE_VERSION` in `engine/src/core/types.ts`. Keep in sync.
    public static let version = 5
}

/// Mirror of `RulePack` in `engine/src/core/types.ts`.
/// Native code types only what the settings UI and pack selection need; rule
/// bodies are forwarded to the engine as the original JSON bytes.
public struct RulePack: Codable, Sendable, Equatable {
    public var schemaVersion: Int
    public var platform: String
    public var revision: Int
    public var minEngineVersion: Int
    public var startPath: String
    public var alwaysAllowRoutes: [String]?
    public var features: [String: FeatureDef]
    public var modes: [String: ModeDef]?
    public var counter: JSONValue?
    public var identity: JSONValue?

    public enum FeatureGroup: String, Codable, Sendable, CaseIterable {
        case content
        case ads
    }

    public struct FeatureDef: Codable, Sendable, Equatable {
        public var title: String
        public var description: String?
        public var group: FeatureGroup
        public var `default`: Bool
        /// `false` → "Coming soon", never applied. Missing → available.
        public var available: Bool?
        public var rules: RuleSet

        public var isAvailable: Bool { available ?? true }
    }

    public struct ModeDef: Codable, Sendable, Equatable {
        public var title: String
        public var description: String?
        public var home: String
        public var allowRoutes: [String]
        public var rules: RuleSet?
        /// Never a saved setting: the browser offers it as a button.
        public var transient: Bool?
        public var offerWhen: OfferWhen?
        /// Pages that end a transient mode, e.g. the Following feed picked from Instagram's own menu.
        public var leaveOn: [LeaveRule]?

        public var isTransient: Bool { transient ?? false }
    }

    public struct LeaveRule: Codable, Sendable, Equatable {
        public var pattern: String
        /// Regex tested against the query ("" or "?…").
        public var search: String?
    }

    /// When a transient mode is offered: every `on` feature enabled, every `off` feature disabled.
    public struct OfferWhen: Codable, Sendable, Equatable {
        public var on: [String]?
        public var off: [String]?
    }

    public struct RuleSet: Codable, Sendable, Equatable {
        public var css: [String]?
        public var dom: [JSONValue]?
        public var routes: [RouteRule]?
        public var network: [JSONValue]?
    }

    public struct RouteRule: Codable, Sendable, Equatable {
        public enum Action: String, Codable, Sendable { case block, redirect }
        public var pattern: String
        /// Regex tested against the query ("" or "?…"); when set, the rule applies only if both match.
        public var search: String?
        public var action: Action
        public var to: String?
        /// Engine-only: follow the redirect on in-app navigation too.
        public var navigateInApp: Bool?
    }
}

/// A rule pack together with the exact bytes it was decoded from (forwarded to
/// the engine) and the declaration order of features and modes.
public struct LoadedRulePack: Sendable, Equatable {
    public let pack: RulePack
    public let data: Data
    public let featureOrder: [String]
    public let modeOrder: [String]

    public init(data: Data) throws {
        let pack = try JSONDecoder().decode(RulePack.self, from: data)
        self.pack = pack
        self.data = data
        let declared = JSONKeyOrder.keys(atPath: ["features"], in: data) ?? []
        self.featureOrder = Self.ordered(declared, keys: Array(pack.features.keys))
        let declaredModes = JSONKeyOrder.keys(atPath: ["modes"], in: data) ?? []
        self.modeOrder = Self.ordered(declaredModes, keys: Array((pack.modes ?? [:]).keys))
    }

    /// Modes the user can pick in settings, in declaration order. Transient modes aren't among them.
    public var listedModes: [String] {
        modeOrder.filter { pack.modes?[$0]?.isTransient == false }
    }

    /// Transient modes the browser offers for these settings: only from normal mode, and only
    /// while their `offerWhen` holds.
    public func offeredTransientModes(for settings: PlatformSettings) -> [String] {
        guard settings.effectiveMode(for: pack) == PlatformSettings.normalMode else { return [] }
        let enabled = settings.effectiveFeatures(for: pack)
        return modeOrder.filter { id in
            guard let def = pack.modes?[id], def.isTransient else { return false }
            let on = def.offerWhen?.on ?? [], off = def.offerWhen?.off ?? []
            return on.allSatisfy { enabled[$0] == true } && off.allSatisfy { enabled[$0] != true }
        }
    }

    /// Features in declaration order for one group.
    public func features(in group: RulePack.FeatureGroup) -> [(id: String, def: RulePack.FeatureDef)] {
        featureOrder.compactMap { id in
            guard let def = pack.features[id], def.group == group else { return nil }
            return (id, def)
        }
    }

    private static func ordered(_ declared: [String], keys: [String]) -> [String] {
        let known = Set(keys)
        var result = declared.filter { known.contains($0) }
        // Fallback for anything the order scan missed.
        result += keys.filter { !result.contains($0) }.sorted()
        return result
    }
}
