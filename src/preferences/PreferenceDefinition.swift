import Foundation

/// Single-source-of-truth declaration for a macro preference: its key and default.
struct PreferenceDefinition<T: MacroPreference & CaseIterable & Equatable> {
    let key: String
    let `default`: T

    /// Read the currently-stored value via `CachedUserDefaults` (cheap on the hot path).
    func read() -> T {
        CachedUserDefaults.macroPref(key, Array(T.allCases))
    }
}
