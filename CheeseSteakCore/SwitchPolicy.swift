//
//  SwitchPolicy.swift
//  Cheese-Steak
//
//  THE RULES. If you want to know "why did the app do that?", start here.
//
//  Given which YubiKeys are plugged in right now, decide what (if anything)
//  should change. This is a pure function: no hardware, no timers, no UI.
//  That makes it easy to read and easy to unit test.
//

import Foundation

/// What the app knows about one plugged-in YubiKey when making a decision.
nonisolated struct ObservedKey: Equatable, Sendable {
    var serial: UInt32
    var isOpenPGPEnabled: Bool
}

/// One change the app should make.
nonisolated enum PlannedAction: Equatable, Sendable, CustomStringConvertible {
    case setOpenPGP(serial: UInt32, enabled: Bool)

    var description: String {
        switch self {
        case let .setOpenPGP(serial, enabled):
            return "\(enabled ? "Enable" : "Disable") OpenPGP on \(serial)"
        }
    }
}

/// Where the app thinks you are, based on the desk key.
nonisolated enum Location: Equatable, Sendable {
    /// The desk (trigger) key is plugged in.
    case atDesk
    /// The desk key is not plugged in.
    case away
    /// The user has not picked both keys yet (or picked the same key twice).
    case notConfigured
}

nonisolated enum SwitchPolicy {

    /// Works out where you are.
    static func location(deskKeySerial: UInt32?, laptopKeySerial: UInt32?, connected: [ObservedKey]) -> Location {
        guard let desk = deskKeySerial, let laptop = laptopKeySerial, desk != laptop else {
            return .notConfigured
        }
        return connected.contains(where: { $0.serial == desk }) ? .atDesk : .away
    }

    /// Decides what to change. Returns an empty list when everything is
    /// already as it should be, so calling this repeatedly is safe.
    ///
    /// The rules:
    ///   - At desk (desk key plugged in):
    ///       1. The desk key's OpenPGP must be ON.
    ///       2. The laptop key's OpenPGP must be OFF (if the laptop key is plugged in).
    ///   - Away (desk key not plugged in):
    ///       3. The laptop key's OpenPGP must be ON (if the laptop key is plugged in).
    ///
    /// The desk key is turned on BEFORE the laptop key is turned off, so there
    /// is never a moment where we've deliberately left you with no OpenPGP key.
    static func plan(deskKeySerial: UInt32?, laptopKeySerial: UInt32?, connected: [ObservedKey]) -> [PlannedAction] {
        let currentLocation = location(deskKeySerial: deskKeySerial, laptopKeySerial: laptopKeySerial, connected: connected)
        guard currentLocation != .notConfigured, let deskSerial = deskKeySerial, let laptopSerial = laptopKeySerial else {
            return []
        }

        let deskKey = connected.first(where: { $0.serial == deskSerial })
        let laptopKey = connected.first(where: { $0.serial == laptopSerial })
        var actions: [PlannedAction] = []

        switch currentLocation {
        case .atDesk:
            // Rule 1
            if let deskKey, !deskKey.isOpenPGPEnabled {
                actions.append(.setOpenPGP(serial: deskSerial, enabled: true))
            }
            // Rule 2
            if let laptopKey, laptopKey.isOpenPGPEnabled {
                actions.append(.setOpenPGP(serial: laptopSerial, enabled: false))
            }
        case .away:
            // Rule 3
            if let laptopKey, !laptopKey.isOpenPGPEnabled {
                actions.append(.setOpenPGP(serial: laptopSerial, enabled: true))
            }
        case .notConfigured:
            break
        }
        return actions
    }
}
