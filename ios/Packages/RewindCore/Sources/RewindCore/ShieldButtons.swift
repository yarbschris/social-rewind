import Foundation

/// A button on the lock screen (Screen Time shield).
public enum ShieldButton: Sendable {
    case primary, secondary
}

/// What a lock-screen button does when tapped.
public enum ShieldButtonResponse: Equatable, Sendable {
    /// Close the lock screen.
    case close
    /// Open Social Rewind on the platform's filtered view (or just the app, without a platform).
    case openFilteredView
    /// Open Social Rewind to ask for the PIN and start a focus break.
    case takeBreak
    /// Open Social Rewind to start post mode on the platform.
    case postMode
}

extension LockPolicy {
    /// What a lock-screen button does now. Decided when tapped, not from the label: iOS can keep
    /// showing a lock screen drawn before a break started or ended. So during a focus session the
    /// primary button is always Close in every layout, and only the secondary one differs
    /// ("Take a break", or "Open in Social Rewind" on a break). A stale label then still closes
    /// with Close, and the other button does the nearest thing to what it says.
    ///
    /// `platform` is nil for an extra app, a category or a token that isn't in any saved selection.
    public func shieldResponse(to button: ShieldButton, platform: Platform?, hasPin: Bool, at now: Date) -> ShieldButtonResponse {
        if focusSession(at: now) != nil {
            guard button == .secondary else { return .close }
            // On a break the platform's filtered view is open. An extra app isn't shielded on a break
            // at all, so its (stale) lock screen just closes.
            if activeBreak(at: now) != nil { return platform == nil ? .close : .openFilteredView }
            return hasPin && canStartBreak(at: now) ? .takeBreak : .close
        }
        switch button {
        case .primary:
            return .openFilteredView
        case .secondary:
            guard let platform, canStartPostMode(for: platform, at: now) else { return .close }
            return .postMode
        }
    }
}
