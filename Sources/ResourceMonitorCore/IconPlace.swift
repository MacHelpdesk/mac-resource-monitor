/// Whether macOS gave the icon a place in the menu bar. A full menu bar leaves out the icons farthest to the left, also
/// from the list behind the chevron, and a new app starts there.
public struct IconPlace: Sendable {
    /// So many looks in a row without a place. After a login, the menu bar needs a while to fill.
    public static let enough = 6
    public var isMissing: Bool { misses >= Self.enough }
    /// Seen with a place twice in a row: while the app starts, it can have one for a moment.
    public var isPlaced: Bool { hits >= 2 }
    private var misses = 0, hits = 0

    public init() {}

    /// `placed` is nil when nobody can see the menu bar. Returns whether to tell the user now: once, not at every start.
    public mutating func see(placed: Bool?, told: Bool) -> Bool {
        hits = placed == true ? min(hits + 1, 2) : 0
        guard placed == false else {
            // What is known already still holds behind a locked screen.
            if placed == true || !isMissing { misses = 0 }
            return false
        }
        misses = min(misses + 1, Self.enough + 1)
        return misses == Self.enough && !told
    }
}
