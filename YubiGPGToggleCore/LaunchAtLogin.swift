//
//  LaunchAtLogin.swift
//  YubiGPG Toggle
//
//  What to tell you after "Launch at login" is switched. macOS can accept the
//  request and still wait for your approval, so go by the resulting status.
//

import ServiceManagement

/// Returns nil if the status is not what was asked for and there is no advice to give.
nonisolated func launchAtLoginMessage(requested: Bool, status: SMAppService.Status) -> String? {
    if requested && status == .requiresApproval {
        return "Launch at login needs your approval in System Settings > General > Login Items"
    }
    guard requested == (status == .enabled) else { return nil }
    return "Launch at login \(requested ? "on" : "off")"
}
