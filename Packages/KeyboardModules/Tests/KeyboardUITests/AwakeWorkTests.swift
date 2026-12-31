import Foundation
import Testing
import os

@testable import KeyboardStore

nonisolated struct AwakeWorkTests {
    /// A process suspended while it holds a lock in the App Group is ended (0xDEAD10CC).
    @Test func iOSWaitsUntilTheWorkEnds() {
        let events = OSAllocatedUnfairLock(initialState: [String]())
        let released = DispatchSemaphore(value: 0)
        let ask: AwakeWork.Ask = { _, activity in
            DispatchQueue.global().async {
                activity(false)
                events.withLock { $0.append("released") }
                released.signal()
            }
        }
        let value = AwakeWork.run("test", ask: ask) {
            events.withLock { $0.append("worked") }
            return 7
        }
        released.wait()
        #expect(value == 7)
        #expect(events.withLock { $0 } == ["worked", "released"])
    }

    @Test func theWorkRunsOnceWhenIOSGivesNoTimeOrRunsOut() {
        var runs = 0
        let refused: AwakeWork.Ask = { _, activity in activity(true) }
        AwakeWork.run("test", ask: refused) { runs += 1 }
        #expect(runs == 1)
        let expiring: AwakeWork.Ask = { _, activity in
            DispatchQueue.global().async { activity(false) }
            DispatchQueue.global().async { activity(true) }
        }
        AwakeWork.run("test", ask: expiring) { runs += 1 }
        #expect(runs == 2)
    }

    @Test func theSystemLetsTheWorkRun() {
        #expect(AwakeWork.run("test") { 3 } == 3)
    }
}
