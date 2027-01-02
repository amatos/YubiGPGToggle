//
//  SwitchPolicy.swift
//  YubiGPG Toggle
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
nonisolated enum PlannedAction: Equatable, Sendable {
    case setOpenPGP(serial: UInt32, enabled: Bool)
}

/// Where the app thinks you are, based on the primary key.
/// In the window, the primary key is the "Preferred key" and the laptop key is the "Fallback key".
nonisolated enum Location: Equatable, Sendable {
    /// The primary (trigger) key is plugged in.
    case atDesk
    /// The primary key is not plugged in.
    case away
    /// The user has not picked both keys yet (or picked the same key twice).
    case notConfigured
}

/// Which plugged-in key has OpenPGP on right now.
nonisolated enum KeyInUse: Equatable, Sendable {
    case primary
    case laptop
    /// One key, but not one of the two picked ones.
    case other(serial: UInt32)
    /// Two or more keys. gpg could use any of them.
    case several(serials: [UInt32])
    case noKey
    /// The primary key might be plugged in but unreadable.
    case unknown
    case notConfigured
}

nonisolated enum SwitchPolicy {

    /// Works out where you are.
    static func location(primaryKeySerial: UInt32?, laptopKeySerial: UInt32?, connected: [ObservedKey]) -> Location {
        guard let primary = primaryKeySerial, let laptop = laptopKeySerial, primary != laptop else {
            return .notConfigured
        }
        return connected.contains(where: { $0.serial == primary }) ? .atDesk : .away
    }

    /// Which key to report as in use, counting every plugged-in YubiKey.
    static func keyInUse(
        primaryKeySerial: UInt32?, laptopKeySerial: UInt32?, connected: [ObservedKey], hasUnreadableYubiKey: Bool
    ) -> KeyInUse {
        guard location(primaryKeySerial: primaryKeySerial, laptopKeySerial: laptopKeySerial, connected: connected) != .notConfigured else {
            return .notConfigured
        }
        guard canDecide(
            primaryKeySerial: primaryKeySerial, laptopKeySerial: laptopKeySerial, connected: connected,
            hasUnreadableYubiKey: hasUnreadableYubiKey
        ) else {
            return .unknown
        }
        let active = connected.filter(\.isOpenPGPEnabled).map(\.serial)
        guard let serial = active.first else { return .noKey }
        if active.count > 1 { return .several(serials: active) }
        if serial == primaryKeySerial { return .primary }
        if serial == laptopKeySerial { return .laptop }
        return .other(serial: serial)
    }

    /// Whether a YubiKey that failed to read with `error` might be the primary key.
    /// A key that answers but reports no serial number can never be picked as one.
    static func couldBePrimaryKey(afterReadError error: any Error) -> Bool {
        error as? ManagementProtocolError != .noSerialNumber
    }

    /// Whether the keys we could read are enough to know where you are.
    /// "Away" means the primary key is missing, and a plugged-in YubiKey that
    /// we could not read might be that key.
    static func canDecide(
        primaryKeySerial: UInt32?, laptopKeySerial: UInt32?, connected: [ObservedKey], hasUnreadableYubiKey: Bool
    ) -> Bool {
        !hasUnreadableYubiKey
            || location(primaryKeySerial: primaryKeySerial, laptopKeySerial: laptopKeySerial, connected: connected) != .away
    }

    /// Decides what to change. Returns an empty list when everything is
    /// already as it should be, so calling this repeatedly is safe.
    ///
    /// The rules:
    ///   - At desk (primary key plugged in):
    ///       1. The primary key's OpenPGP must be ON.
    ///       2. The laptop key's OpenPGP must be OFF (if the laptop key is plugged in).
    ///   - Away (primary key not plugged in):
    ///       3. The laptop key's OpenPGP must be ON (if the laptop key is plugged in).
    ///
    /// The primary key is turned on BEFORE the laptop key is turned off, so there
    /// is never a moment where we've deliberately left you with no OpenPGP key.
    static func plan(primaryKeySerial: UInt32?, laptopKeySerial: UInt32?, connected: [ObservedKey]) -> [PlannedAction] {
        let currentLocation = location(primaryKeySerial: primaryKeySerial, laptopKeySerial: laptopKeySerial, connected: connected)
        guard currentLocation != .notConfigured, let primarySerial = primaryKeySerial, let laptopSerial = laptopKeySerial else {
            return []
        }

        let primaryKey = connected.first(where: { $0.serial == primarySerial })
        let laptopKey = connected.first(where: { $0.serial == laptopSerial })
        var actions: [PlannedAction] = []

        switch currentLocation {
        case .atDesk:
            // Rule 1
            if let primaryKey, !primaryKey.isOpenPGPEnabled {
                actions.append(.setOpenPGP(serial: primarySerial, enabled: true))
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
