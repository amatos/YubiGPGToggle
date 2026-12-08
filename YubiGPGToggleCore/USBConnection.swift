//
//  USBConnection.swift
//  YubiGPG Toggle
//
//  Where a YubiKey is plugged in: straight into the Mac, or through a hub/dock.
//
//  macOS's smart card reader list and its USB device list are separate, and
//  nothing links one to the other. Both YubiKeys usually even have the same
//  USB product name ("YubiKey OTP+FIDO+CCID"). What does differ is the
//  firmware version: the YubiKey reports it as the USB `bcdDevice` value, and
//  we can also read it over the smart card. This file matches the two up.
//
//  This file is shared between the app and the unit tests, so it must not
//  touch any hardware. The code that reads the USB device list is
//  USBDeviceScanner.swift in the app target.
//

import Foundation

/// How a YubiKey is connected to the Mac.
nonisolated enum USBConnection: Hashable, Sendable, CustomStringConvertible {
    /// Directly in one of the Mac's own ports.
    case macPort
    /// In a USB port, with no hub in between, but we cannot tell whether
    /// that port belongs to the Mac (for example a Thunderbolt dock's own
    /// USB controller looks like this).
    case usbPort
    /// Behind one or more USB hubs, which is what a dock or hub looks like.
    /// (Hub names are generic, e.g. "USB2.0 Hub", so we do not show them.)
    case hub

    var description: String {
        switch self {
        case .macPort: return "In the Mac"
        case .usbPort: return "In a USB port"
        case .hub: return "Via a hub or dock"
        }
    }
}

/// One YubiKey as it appears in the Mac's USB device list.
nonisolated struct USBYubiKeyDevice: Hashable, Sendable {
    /// USB product name, e.g. "YubiKey OTP+FIDO+CCID".
    var productName: String
    /// USB `bcdDevice`, which is the firmware version (0x0571 = 5.7.1).
    var bcdDevice: UInt16
    var connection: USBConnection
}

nonisolated enum USBConnectionMatcher {

    /// Works out where the YubiKey behind a smart card reader is plugged in.
    ///
    /// - Parameters:
    ///   - slotName: the reader's name, e.g. "Yubico YubiKey OTP+FIDO+CCID 01".
    ///   - firmware: the key's firmware version, read over the smart card.
    ///   - devices: every YubiKey in the USB device list.
    /// - Returns: nil when we cannot tell for sure (e.g. two identical keys
    ///   with the same firmware, plugged in different places).
    static func connection(
        forSlotName slotName: String,
        firmware: FirmwareVersion?,
        among devices: [USBYubiKeyDevice]
    ) -> USBConnection? {
        var candidates = devices.filter { Self.slotName(slotName, matchesProductName: $0.productName) }
        if candidates.count > 1, let firmware {
            candidates = candidates.filter { $0.bcdDevice == firmware.bcdDevice }
        }
        // If every remaining candidate is plugged in the same way, the answer
        // is the same whichever one it really is.
        guard let first = candidates.first,
              candidates.allSatisfy({ $0.connection == first.connection }) else {
            return nil
        }
        return first.connection
    }

    /// Apple silicon's built-in USB controllers are named like
    /// "AppleT8132USBXHCI". A Thunderbolt dock's own USB controller shows up
    /// under a different class, so anything else is reported as "a USB port".
    static func isBuiltInController(className: String) -> Bool {
        className.hasPrefix("AppleT") && className.hasSuffix("USBXHCI")
    }

    /// Reader names are the USB vendor + product name, with " 01", " 02", ...
    /// added when several readers share a name.
    static func slotName(_ slotName: String, matchesProductName productName: String) -> Bool {
        var base = Substring(slotName)
        if let space = base.lastIndex(of: " "),
           base[base.index(after: space)...].allSatisfy(\.isNumber),
           base.index(after: space) < base.endIndex {
            base = base[..<space]
        }
        return base == productName || base.hasSuffix(" " + productName)
    }
}
