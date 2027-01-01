//
//  LaunchAtLoginTests.swift
//  YubiGPGToggleTests
//

import ServiceManagement
import Testing

struct LaunchAtLoginTests {

    @Test func pendingApprovalPointsToSystemSettings() throws {
        let message = try #require(launchAtLoginMessage(requested: true, status: .requiresApproval))
        #expect(message.contains("System Settings > General > Login Items"))
    }

    @Test func reportsOnAndOffWhenTheStatusMatches() {
        #expect(launchAtLoginMessage(requested: true, status: .enabled) == "Launch at login on")
        #expect(launchAtLoginMessage(requested: false, status: .notRegistered) == "Launch at login off")
    }

    @Test func neverClaimsAChangeThatDidNotHappen() {
        #expect(launchAtLoginMessage(requested: true, status: .notRegistered) == nil)
        #expect(launchAtLoginMessage(requested: false, status: .enabled) == nil)
    }
}
