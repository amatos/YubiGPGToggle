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
