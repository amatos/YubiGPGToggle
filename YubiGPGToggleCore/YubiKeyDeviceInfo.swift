//
//  YubiKeyDeviceInfo.swift
//  YubiGPG Toggle
//
//  What kind of YubiKey a key is (e.g. "YubiKey 5C Nano"), worked out from
//  the form factor and firmware version the key reports about itself.
//
//  This file is shared between the app and the unit tests, so it must not
//  touch any hardware.
//

import Foundation

/// A YubiKey firmware version, e.g. 5.7.1.
nonisolated struct FirmwareVersion: Comparable, Hashable, Codable, Sendable, CustomStringConvertible {
    var major: UInt8
    var minor: UInt8
    var patch: UInt8

    init(_ major: UInt8, _ minor: UInt8, _ patch: UInt8) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    /// Reads the USB `bcdDevice` value, which YubiKeys set to their firmware
    /// version one digit per nibble: 0x0571 means 5.7.1.
    init(bcdDevice: UInt16) {
        self.init(UInt8(bcdDevice >> 8), UInt8((bcdDevice >> 4) & 0x0F), UInt8(bcdDevice & 0x0F))
    }

    /// The same version as USB `bcdDevice` would show it.
    /// Only meaningful when minor and patch are below 16.
    var bcdDevice: UInt16 {
        UInt16(major) << 8 | UInt16(minor & 0x0F) << 4 | UInt16(patch & 0x0F)
    }

    var description: String { "\(major).\(minor).\(patch)" }

    static func < (lhs: FirmwareVersion, rhs: FirmwareVersion) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }
}

/// The physical shape of a YubiKey, as the FORM_FACTOR byte of the
/// management config reports it.
///
/// Values come from yubikey-manager, `yubikit/management.py`, class `FORM_FACTOR`.
nonisolated struct YubiKeyFormFactor: Hashable, Codable, Sendable {
    let rawValue: UInt8

    enum Shape: Equatable, Sendable {
        case unknown, usbAKeychain, usbANano, usbCKeychain, usbCNano, usbCLightning, usbABio, usbCBio
    }

    /// The low four bits say which shape it is.
    var shape: Shape {
        switch rawValue & 0x0F {
        case 0x01: return .usbAKeychain
        case 0x02: return .usbANano
        case 0x03: return .usbCKeychain
        case 0x04: return .usbCNano
        case 0x05: return .usbCLightning
        case 0x06: return .usbABio
        case 0x07: return .usbCBio
        default: return .unknown
        }
    }

    /// Bit 0x80 marks a FIPS model.
    var isFIPS: Bool { rawValue & 0x80 != 0 }
    /// Bit 0x40 marks a blue "Security Key" (FIDO only) model.
    var isSecurityKey: Bool { rawValue & 0x40 != 0 }

    var isUSBC: Bool {
        [.usbCKeychain, .usbCNano, .usbCLightning, .usbCBio].contains(shape)
    }
}

/// Everything we know about which model a YubiKey is.
///
/// This comes from the Management applet, which we may only read while the
/// key's OpenPGP applet is off (see OpenPGPProtocol.swift). The app saves it
/// by serial number so it can still be shown after OpenPGP is turned on.
nonisolated struct YubiKeyDeviceInfo: Hashable, Codable, Sendable {
    var formFactor: YubiKeyFormFactor
    var firmwareVersion: FirmwareVersion
    var hasNFC: Bool

    /// The model name, following the same rules as `ykman info`,
    /// e.g. "YubiKey 5C Nano", "YubiKey 5 NFC", "Security Key C NFC".
    var modelName: String {
        let nfc = hasNFC ? " NFC" : ""
        if formFactor.isSecurityKey {
            return "Security Key" + (formFactor.isUSBC ? " C" : "") + nfc
        }
        var name: String
        switch formFactor.shape {
        case .usbABio: name = "YubiKey Bio"
        case .usbCBio: name = "YubiKey C Bio"
        case .usbAKeychain: name = "YubiKey \(firmwareVersion.major)" + nfc
        case .usbANano: name = "YubiKey \(firmwareVersion.major) Nano"
        case .usbCKeychain: name = "YubiKey \(firmwareVersion.major)C" + nfc
        case .usbCNano: name = "YubiKey \(firmwareVersion.major)C Nano"
        case .usbCLightning: name = "YubiKey \(firmwareVersion.major)Ci"
        case .unknown: name = "YubiKey \(firmwareVersion.major)" + nfc
        }
        if formFactor.isFIPS {
            name += " FIPS"
        }
        return name
    }
}
