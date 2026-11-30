import Foundation
import KeyboardStore
import OSLog
import Synchronization

/// Notes what goes wrong with the keyboard itself in `KeyboardHealthLog`, one line per event, each with the memory left:
/// the main thread stalling a second or more (keys that don't answer), a memory warning, and a keyboard opening while
/// controllers from earlier apps are still alive, which iOS should have let go.
@MainActor enum KeyboardHealth {
    /// The keyboard controllers alive in this process, this one included.
    private(set) static var alive = 0
    private static var warned: TimeInterval = -.infinity
    nonisolated private static let log = Logger(subsystem: "com.shahidy.iikb", category: "health")

    nonisolated static func note(_ line: String) {
        let memory = "\(KeyboardMemory.available >> 20) MB left of \(KeyboardMemory.limit >> 20)"
        log.error("\(line, privacy: .public): \(memory, privacy: .public)")
        KeyboardHealthLog.write("\(line): \(memory)")
    }

    static func loaded() {
        alive += 1
        Watchdog.start()
    }

    static func appeared(in app: String?) {
        guard alive > 1 else { return }
        note("the keyboard appeared in \(app ?? "an unknown app") with \(alive) controllers alive")
    }

    static func closed() {
        alive -= 1
    }

    /// Whether this is the first controller to hear this warning: iOS tells every live controller at once.
    static func firstToHear() -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        defer { warned = now }
        guard now - warned > 1 else { return false }
        note("the keyboard got a memory warning with \(alive) controllers alive")
        return true
    }
}

/// Watches the main thread from a queue of its own: when it hasn't answered for a second or more, it notes how long, once
/// it answers again. Time the process spent suspended isn't a stall, so a gap between checks starts the count over.
nonisolated private enum Watchdog {
    private struct State {
        var answered: TimeInterval
        var checked: TimeInterval
        var stalledSince: TimeInterval?
    }

    private static let state = Mutex(State(answered: now, checked: now))
    private static let queue = DispatchQueue(label: "com.shahidy.iikb.keyboard.watchdog", qos: .utility)
    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private static let timer: DispatchSourceTimer = {
        // timer: a hang watchdog
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 0.5, repeating: 0.5)
        timer.setEventHandler(handler: check)
        timer.resume()
        return timer
    }()

    static func start() {
        _ = timer
    }

    private static func check() {
        let now = now
        state.withLock { state in
            if now - state.checked > 2 {
                state.answered = now
                state.stalledSince = nil
            } else if now - state.answered >= 1, state.stalledSince == nil {
                state.stalledSince = state.answered
            }
            state.checked = now
        }
        DispatchQueue.main.async(execute: answer)
    }

    private static func answer() {
        let now = now
        let stalledSince = state.withLock { state in
            defer {
                state.answered = now
                state.stalledSince = nil
            }
            return state.stalledSince
        }
        guard let stalledSince else { return }
        KeyboardHealth.note(
            "the keyboard's main thread stalled for \(String(format: "%.1f", now - stalledSince)) s, so taps waited")
    }
}
