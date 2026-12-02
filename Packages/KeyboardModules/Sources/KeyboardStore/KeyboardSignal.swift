import Foundation
import notify

/// Cross-process Darwin signals and shared state for keyboard lifecycle (`appeared`), photo access, and stopping
/// Darwin observers, so the keyboard controller does not couple to `Dictation`.
public enum KeyboardSignal {
    public static func observeAppeared(_ handler: @escaping @MainActor @Sendable (UInt64?) -> Void) -> Int32 {
        Dictation.observe(.appeared, handler)
    }

    public static func sendAppeared(from keyboard: UInt64) {
        Dictation.send(.appeared, from: keyboard)
    }

    public static func observePhotos(_ handler: @escaping @MainActor @Sendable () -> Void) -> Int32 {
        Dictation.observe(.photos, handler)
    }

    public static var photosAllowed: Bool {
        Dictation.photosAllowed
    }

    public static func stopObserving(_ token: Int32) {
        notify_cancel(token)
    }
}
