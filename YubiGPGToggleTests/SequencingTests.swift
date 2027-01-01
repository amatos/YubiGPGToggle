//
//  SequencingTests.swift
//  YubiGPGToggleTests
//

import Testing

struct SequencingTests {

    private struct ReadError: Error, Equatable {
        var attempt: Int
    }

    // MARK: Running planned actions

    /// Docking with the primary key off and the laptop key on.
    let dockingPlan = SwitchPolicy.plan(primaryKeySerial: 1, laptopKeySerial: 2, connected: [
        ObservedKey(serial: 1, isOpenPGPEnabled: false),
        ObservedKey(serial: 2, isOpenPGPEnabled: true),
    ])

    @Test func laptopKeyIsLeftAloneWhenEnablingPrimaryKeyFails() async {
        var attempted: [PlannedAction] = []
        await runUntilFailure(dockingPlan) { action in
            attempted.append(action)
            return false
        }
        #expect(attempted == [.setOpenPGP(serial: 1, enabled: true)])
    }

    @Test func everyActionRunsInOrderWhenAllSucceed() async {
        var attempted: [PlannedAction] = []
        await runUntilFailure(dockingPlan) { action in
            attempted.append(action)
            return true
        }
        #expect(attempted == [.setOpenPGP(serial: 1, enabled: true), .setOpenPGP(serial: 2, enabled: false)])
    }

    // MARK: Retrying a read

    @Test func successfulReadIsNotRepeated() async throws {
        var attempts = 0
        try await retryingOnce { attempts += 1 }
        #expect(attempts == 1)
    }

    @Test func failedReadIsRetried() async throws {
        var attempts = 0
        let result = try await retryingOnce {
            attempts += 1
            if attempts == 1 { throw ReadError(attempt: attempts) }
            return "key"
        }
        #expect(result == "key")
        #expect(attempts == 2)
    }

    @Test func secondFailureIsReportedWithoutAThirdAttempt() async {
        var attempts = 0
        await #expect(throws: ReadError(attempt: 2)) {
            try await retryingOnce {
                attempts += 1
                throw ReadError(attempt: attempts)
            }
        }
        #expect(attempts == 2)
    }

    // MARK: Checking again after a skipped check

    @Test func skippedCheckIsRepeatedUntilOneIsDone() async {
        var attempts = 0
        await runUntilDone(delays: [.zero, .zero, .zero]) {
            attempts += 1
            return attempts == 2
        }
        #expect(attempts == 2)
    }

    @Test func checksStopWhenTheDelaysRunOut() async {
        var attempts = 0
        await runUntilDone(delays: [.zero, .zero, .zero]) {
            attempts += 1
            return false
        }
        #expect(attempts == 3)
    }

    @MainActor @Test func cancellingStopsFurtherChecks() async {
        var attempts = 0
        // Never waits this long: cancelling the task ends the delay.
        let checks = Task {
            await runUntilDone(delays: [.zero, .seconds(60)]) {
                attempts += 1
                return false
            }
        }
        while attempts == 0 { await Task.yield() }
        checks.cancel()
        await checks.value
        #expect(attempts == 1)
    }

    // MARK: One change at a time

    @MainActor private final class Owner {
        var isBusy = false
    }

    @MainActor @Test func doubleClickStartsOnlyOneChange() async throws {
        let owner = Owner()
        var changes = 0
        let first = startIfIdle(owner, \.isBusy, settleDelay: .zero) { changes += 1 }
        #expect(owner.isBusy)
        let second = startIfIdle(owner, \.isBusy, settleDelay: .zero) { changes += 1 }
        #expect(second == nil)
        try await #require(first).value
        #expect(changes == 1)
    }

    @MainActor @Test func staysBusyWhileTheKeyReboots() async throws {
        let owner = Owner()
        var isWritten = false
        // Never waits this long: cancelling the task ends the delay.
        let change = try #require(startIfIdle(owner, \.isBusy, settleDelay: .seconds(60)) { isWritten = true })
        while !isWritten { await Task.yield() }
        // Let the task run on to the delay, or past it if the delay is missing.
        for _ in 0..<100 { await Task.yield() }
        #expect(owner.isBusy)
        #expect(startIfIdle(owner, \.isBusy, settleDelay: .zero) {} == nil)
        change.cancel()
        await change.value
        #expect(!owner.isBusy)
    }

    @MainActor @Test func anotherChangeCanStartAfterTheFirstFinishes() async throws {
        let owner = Owner()
        var wasBusyDuringChange = false
        try await #require(startIfIdle(owner, \.isBusy, settleDelay: .zero) { wasBusyDuringChange = owner.isBusy }).value
        #expect(wasBusyDuringChange)
        #expect(!owner.isBusy)
        #expect(startIfIdle(owner, \.isBusy, settleDelay: .zero) {} != nil)
    }
}
