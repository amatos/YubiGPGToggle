//
//  Sequencing.swift
//  YubiGPG Toggle
//
//  What happens when a step fails. Kept apart from the hardware code so the
//  tests can make steps fail on purpose.
//

/// Carries out the actions in order and stops at the first failure.
/// Later actions rely on earlier ones: the laptop key must never be turned off
/// if turning the primary key on failed.
/// - Parameter perform: does one action and returns `false` if it failed.
func runUntilFailure(
    _ actions: [PlannedAction],
    isolation: isolated (any Actor)? = #isolation,
    perform: (PlannedAction) async -> Bool
) async {
    for action in actions {
        guard await perform(action) else { return }
    }
}

/// Runs `body`, and once more if it throws. A second error is passed on.
func retryingOnce<T>(
    isolation: isolated (any Actor)? = #isolation,
    _ body: () async throws -> T
) async throws -> T {
    do {
        return try await body()
    } catch {
        return try await body()
    }
}

/// Waits for each delay in turn and then runs `body`, until it returns `true`,
/// the delays run out, or the task is cancelled.
func runUntilDone(
    delays: [Duration],
    isolation: isolated (any Actor)? = #isolation,
    _ body: () async -> Bool
) async {
    for delay in delays {
        // This clock stops while the Mac sleeps, so waits do not run out before it wakes.
        try? await Task.sleep(for: delay, clock: .suspending)
        guard !Task.isCancelled else { return }
        if await body() { return }
    }
}

/// Starts `body`, unless the owner's busy flag is already set. The flag is set
/// before this returns, so a double-click cannot start two changes, and is
/// cleared `settleDelay` after `body` finishes. The key reboots in that time, so
/// another change would fail with "not plugged in".
/// - Returns: the started task, or nil if the owner was busy.
@MainActor
func startIfIdle<Owner: AnyObject>(
    _ owner: Owner,
    _ isBusy: ReferenceWritableKeyPath<Owner, Bool>,
    settleDelay: Duration,
    body: @escaping @MainActor () async -> Void
) -> Task<Void, Never>? {
    guard !owner[keyPath: isBusy] else { return nil }
    owner[keyPath: isBusy] = true
    return Task {
        await body()
        try? await Task.sleep(for: settleDelay)
        owner[keyPath: isBusy] = false
    }
}
