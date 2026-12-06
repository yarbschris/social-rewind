import Foundation

/// A focus schedule: a weekly window when every platform's picked app, post mode and Social
/// Rewind's filtered view are locked, plus any extra apps the user picked for it. Replaces sleep
/// mode (ADR 0017's successor, plan `docs/plans/focus-schedules.md`).
public struct FocusSchedule: Codable, Sendable, Equatable, Identifiable {
    /// Which starting point it was made from. Only picks its icon, so renaming it keeps the icon.
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case work, sleep, custom
    }

    public var id: UUID
    public var name: String
    public var window: WeeklyWindow
    public var enabled: Bool
    public var kind: Kind

    public init(id: UUID = UUID(), name: String, window: WeeklyWindow, enabled: Bool = true, kind: Kind = .custom) {
        self.id = id
        self.name = name
        self.window = window
        self.enabled = enabled
        self.kind = kind
    }

    // Missing keys fall back to defaults, so schedules saved by an older build still load.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Focus"
        window = try c.decode(WeeklyWindow.self, forKey: .window)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        // Saved before schedules had a kind (or by a later build with a new one): judge by the
        // migrated sleep id and the starting points' names.
        kind = (try? c.decodeIfPresent(Kind.self, forKey: .kind)) ?? Self.guessKind(id: id, name: name)
    }

    static func guessKind(id: UUID, name: String) -> Kind {
        if id == FocusSettings.migratedSleepID || name == "Sleep" { return .sleep }
        if name == "Work" { return .work }
        return .custom
    }

    /// The minutes of the week it covers (none when off).
    public var minutesOfWeek: IndexSet { enabled ? window.minutesOfWeek : IndexSet() }

    /// Starting points offered when adding a schedule.
    public static func work() -> FocusSchedule {
        FocusSchedule(name: "Work", window: WeeklyWindow(start: TimeOfDay(hour: 9, minute: 0), end: TimeOfDay(hour: 17, minute: 0),
                                                        weekdays: [2, 3, 4, 5, 6]), kind: .work)
    }

    public static func sleep() -> FocusSchedule {
        FocusSchedule(name: "Sleep", window: WeeklyWindow(start: TimeOfDay(hour: 22, minute: 0), end: TimeOfDay(hour: 7, minute: 0)),
                      kind: .sleep)
    }

    public static func custom() -> FocusSchedule {
        FocusSchedule(name: "", window: WeeklyWindow(start: TimeOfDay(hour: 18, minute: 0), end: TimeOfDay(hour: 20, minute: 0),
                                                    weekdays: []), kind: .custom)
    }
}

/// Every focus schedule, for all platforms.
public struct FocusSettings: Codable, Sendable, Equatable {
    /// How long a PIN break lasts.
    public static let breakMinutes = 15
    /// The id the old sleep mode gets as a schedule, so the migration gives the same result every
    /// time it runs (the app and the extensions may each run it before the app saves).
    public static let migratedSleepID = UUID(uuidString: "5EE9D1A0-0000-4000-8000-000000000001")!

    public var schedules: [FocusSchedule]

    public init(schedules: [FocusSchedule] = []) {
        self.schedules = schedules
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schedules = try c.decodeIfPresent([FocusSchedule].self, forKey: .schedules) ?? []
    }

    /// Sleep mode as a schedule named "Sleep", on or off as it was.
    public init(migrating sleep: SleepSettings) {
        self.init(schedules: [FocusSchedule(id: Self.migratedSleepID, name: "Sleep", window: sleep.window, enabled: sleep.enabled,
                                            kind: .sleep)])
    }

    public func schedule(_ id: UUID) -> FocusSchedule? { schedules.first { $0.id == id } }

    /// Enabled schedules whose window contains `now`.
    public func running(at now: Date, calendar: Calendar) -> [FocusSchedule] {
        schedules.filter { $0.enabled && $0.window.interval(containing: now, calendar: calendar) != nil }
    }

    /// What's running now and until when. Overlapping or back-to-back schedules count as one
    /// session that ends with the last of them.
    public struct Session: Equatable, Sendable {
        public var schedules: [FocusSchedule]
        public var end: Date
        public var start: Date

        /// "Work", "Work and Sleep".
        public var name: String {
            schedules.map(\.name).formatted(.list(type: .and))
        }
    }

    public func session(at now: Date, calendar: Calendar) -> Session? {
        let enabled = schedules.filter(\.enabled)
        let occurrences = enabled.compactMap { s in s.window.interval(containing: now, calendar: calendar).map { (s, $0) } }
        guard var end = occurrences.map(\.1.end).max(), let start = occurrences.map(\.1.start).min() else { return nil }
        // Follow schedules that start exactly as (or before) the session ends. Bounded.
        for _ in 0..<(enabled.count * 8) {
            guard let later = enabled.compactMap({ $0.window.interval(containing: end, calendar: calendar)?.end }).max(),
                  later > end else { break }
            end = later
        }
        return Session(schedules: occurrences.map(\.0), end: end, start: start)
    }

    /// When the schedule next starts after `now`.
    public func nextStart(of id: UUID, after now: Date, calendar: Calendar) -> Date? {
        guard let s = schedule(id), s.enabled else { return nil }
        return s.window.nextStart(after: now, calendar: calendar)
    }
}

/// A PIN break from a running focus session. Saved in the App Group so the shield extensions see it.
/// It only counts while a session is running, and only opens Social Rewind's filtered view and the
/// schedules' extra apps: the platforms' own apps stay shielded.
public struct FocusBreak: Codable, Sendable, Equatable {
    public var start: Date
    public var end: Date

    public init(start: Date, end: Date) {
        self.start = start
        self.end = end
    }

    public func isActive(at now: Date) -> Bool { start <= now && now < end }

    /// A break starting now: `FocusSettings.breakMinutes` long, but never past the session's end.
    public static func starting(at now: Date, sessionEnd: Date) -> FocusBreak {
        FocusBreak(start: now, end: min(now.addingTimeInterval(TimeInterval(FocusSettings.breakMinutes * 60)), sessionEnd))
    }

    /// Screen Time activity names for re-locking the extra apps when the break ends.
    public static let activity = "focusbreak.main"
    public static let backupActivity = "focusbreak.backup"
}
