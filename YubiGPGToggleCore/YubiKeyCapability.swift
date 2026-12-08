//
//  YubiKeyCapability.swift
//  YubiGPG Toggle
//
//  The YubiKey "applications" (OTP, FIDO, OpenPGP, PIV, ...) as the bit flags
//  the YubiKey itself uses in its management configuration.
//
//  This file is shared between the app and the unit tests (see the
//  YubiGPGToggleCore folder), so it must not touch any hardware.
//

import Foundation

/// A set of YubiKey applications, stored as the same 16-bit bitmask the
/// YubiKey uses on the wire.
///
/// The bit values come from Yubico's own tool, yubikey-manager (`ykman`):
/// `yubikit/management.py`, class `CAPABILITY`. If Yubico ever adds an
/// application, its bit will simply be carried through untouched, because we
/// only ever flip the OpenPGP bit and leave every other bit as we found it.
nonisolated struct YubiKeyCapability: OptionSet, Hashable, Sendable {
    let rawValue: UInt16

    static let otp     = YubiKeyCapability(rawValue: 0x0001)
    static let u2f     = YubiKeyCapability(rawValue: 0x0002)
    static let openPGP = YubiKeyCapability(rawValue: 0x0008)
    static let piv     = YubiKeyCapability(rawValue: 0x0010)
    static let oath    = YubiKeyCapability(rawValue: 0x0020)
    static let hsmAuth = YubiKeyCapability(rawValue: 0x0100)
    static let fido2   = YubiKeyCapability(rawValue: 0x0200)

    /// The applications that are reached over the smart card (CCID) interface.
    ///
    /// This app talks to the YubiKey over that same smart card interface. If
    /// all of these were turned off, the YubiKey would stop showing up as a
    /// smart card and this app could never talk to it again (you would need
    /// `ykman` to fix it). We use this set to refuse such a change.
    static let smartCardApplications: YubiKeyCapability = [.openPGP, .piv, .oath, .hsmAuth]
}
