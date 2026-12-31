import Foundation

/// Work that holds a file lock in the App Group. iOS ends a process it suspends while one is held (0xDEAD10CC), and it
/// suspends the keyboard moments after it hides, just as its last saves run, so iOS is asked to wait for them.
nonisolated enum AwakeWork {
    typealias Ask = @Sendable (_ reason: String, _ activity: @escaping @Sendable (_ expired: Bool) -> Void) -> Void

    static let system: Ask = { reason, activity in
        ProcessInfo.processInfo.performExpiringActivity(withReason: reason, using: activity)
    }

    /// Runs `body` on the caller's thread, once, while iOS keeps the process awake. When iOS gives no time, or doesn't
    /// answer within a second, `body` runs all the same. Not for the main thread: it waits for iOS's answer.
    static func run<T>(_ reason: String, ask: Ask = system, _ body: () throws -> T) rethrows -> T {
        let answered = DispatchSemaphore(value: 0)
        let done = DispatchSemaphore(value: 0)
        ask(reason) { expired in
            answered.signal()
            // iOS holds the process awake until this returns; it calls again, expired, if its time runs out first.
            if !expired { done.wait() }
        }
        defer { done.signal() }
        // timer: iOS's suspension answer
        _ = answered.wait(timeout: .now() + 1)
        return try body()
    }
}
