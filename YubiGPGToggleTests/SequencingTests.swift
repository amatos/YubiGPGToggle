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
}
