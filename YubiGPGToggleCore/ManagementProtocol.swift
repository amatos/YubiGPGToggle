//
//  ManagementProtocol.swift
//  YubiGPG Toggle
//
//  The bytes we send to, and read back from, the YubiKey "Management"
//  application. This is the same protocol `ykman config usb ...` uses.
//
//  This file only builds and parses bytes; it never talks to hardware.
//  The code that actually sends these bytes is YubiKeyCardReader.swift
//  in the app target. Keeping them apart lets the unit tests cover all
//  of the byte handling without a YubiKey plugged in.
//
//  Reference: Yubico's yubikey-manager source, `yubikit/management.py`.
//

import Foundation

/// Errors raised while parsing YubiKey responses, or when a change is refused.
nonisolated enum ManagementProtocolError: Error, Equatable, CustomStringConvertible {
    case responseTooShort
    case lengthMismatch(declared: Int, actual: Int)
    case truncatedTLV(atOffset: Int)
    case missingTag(UInt8)
    case noSerialNumber
    case configLocked
    case wouldDisableSmartCardInterface

    var description: String {
        switch self {
        case .responseTooShort:
            return "YubiKey config response was empty"
        case let .lengthMismatch(declared, actual):
            return "YubiKey config response says \(declared) bytes but has \(actual)"
        case let .truncatedTLV(offset):
            return "YubiKey config response is cut off at byte \(offset)"
        case let .missingTag(tag):
            return String(format: "YubiKey config response has no tag 0x%02X", tag)
        case .noSerialNumber:
            return "The key does not report a serial number, so this app cannot use it"
        case .configLocked:
            return "The key has a configuration lock code; this app cannot change it"
        case .wouldDisableSmartCardInterface:
            return "Refused: it would turn off every smart card app, and the key would become unreachable"
        }
    }
}

/// The parts of a YubiKey's configuration this app cares about.
nonisolated struct YubiKeyDeviceConfig: Equatable, Sendable {
    /// The serial number printed on the key and shown by `ykman list`.
    var serial: UInt32?
    /// The applications currently turned on over USB.
    var usbEnabled: YubiKeyCapability
    /// True when someone has set a configuration lock code with
    /// `ykman config set-lock-code`. We cannot change a locked key.
    var isConfigLocked: Bool
    /// The physical shape (USB-A/C, keychain/nano, ...).
    var formFactor: YubiKeyFormFactor? = nil
    var firmwareVersion: FirmwareVersion? = nil
    /// The applications this model supports over NFC. Nil or empty: no NFC.
    var nfcSupported: YubiKeyCapability? = nil

    var isOpenPGPEnabled: Bool { usbEnabled.contains(.openPGP) }

    /// Which model this is, or nil if the key did not report its firmware version.
    var deviceInfo: YubiKeyDeviceInfo? {
        guard let firmwareVersion else { return nil }
        return YubiKeyDeviceInfo(
            formFactor: formFactor ?? YubiKeyFormFactor(rawValue: 0),
            firmwareVersion: firmwareVersion,
            hasNFC: !(nfcSupported ?? []).isEmpty
        )
    }
}

/// Constants and helpers for the YubiKey Management application.
nonisolated enum ManagementProtocol {

    // MARK: - Commands (APDUs)

    /// Application ID of the Management application. Sent with SELECT.
    static let applicationID = Data([0xA0, 0x00, 0x00, 0x05, 0x27, 0x47, 0x11, 0x17])

    /// Standard ISO 7816 SELECT instruction (picks which app on the card we talk to).
    static let instructionSelect: UInt8 = 0xA4
    /// Read the device configuration.
    static let instructionReadConfig: UInt8 = 0x1D
    /// Write (change) the device configuration.
    static let instructionWriteConfig: UInt8 = 0x1C

    /// The status word a smart card returns when a command succeeded.
    static let statusSuccess: UInt16 = 0x9000

    // MARK: - Tags inside the configuration

    /// Each config field is sent as Tag-Length-Value. These are the tags.
    enum Tag {
        static let serial: UInt8 = 0x02
        static let usbEnabled: UInt8 = 0x03
        static let formFactor: UInt8 = 0x04
        static let firmwareVersion: UInt8 = 0x05
        static let configLock: UInt8 = 0x0A
        /// Asks the YubiKey to reboot after a write so the change takes effect.
        static let reboot: UInt8 = 0x0C
        static let nfcSupported: UInt8 = 0x0D
    }

    // MARK: - Parsing

    /// Splits Tag-Length-Value bytes into a dictionary of tag -> value.
    ///
    /// The YubiKey config uses one-byte tags and one-byte lengths, so we keep
    /// this simple and do not support longer forms.
    static func parseTLVs(_ bytes: Data) throws -> [UInt8: Data] {
        let bytes = Array(bytes)  // plain array so indexes start at 0
        var result: [UInt8: Data] = [:]
        var index = 0
        while index < bytes.count {
            guard index + 1 < bytes.count else { throw ManagementProtocolError.truncatedTLV(atOffset: index) }
            let tag = bytes[index]
            let length = Int(bytes[index + 1])
            let valueStart = index + 2
            let valueEnd = valueStart + length
            guard valueEnd <= bytes.count else { throw ManagementProtocolError.truncatedTLV(atOffset: index) }
            result[tag] = Data(bytes[valueStart..<valueEnd])
            index = valueEnd
        }
        return result
    }

    /// Parses the response to READ CONFIG.
    ///
    /// The response is one length byte followed by that many bytes of TLVs.
    /// Newer YubiKeys (firmware 5.6+) can split their config over several
    /// "pages"; everything we need is always on the first page, so we only
    /// read that one.
    static func parseReadConfigResponse(_ response: Data) throws -> YubiKeyDeviceConfig {
        let bytes = Array(response)
        guard let declaredLength = bytes.first.map(Int.init) else {
            throw ManagementProtocolError.responseTooShort
        }
        let tlvBytes = Data(bytes.dropFirst())
        guard tlvBytes.count == declaredLength else {
            throw ManagementProtocolError.lengthMismatch(declared: declaredLength, actual: tlvBytes.count)
        }
        let tags = try parseTLVs(tlvBytes)

        guard let enabledBytes = tags[Tag.usbEnabled] else {
            throw ManagementProtocolError.missingTag(Tag.usbEnabled)
        }

        return YubiKeyDeviceConfig(
            serial: tags[Tag.serial].map { UInt32(truncatingIfNeeded: bigEndianInteger($0)) },
            usbEnabled: YubiKeyCapability(rawValue: UInt16(truncatingIfNeeded: bigEndianInteger(enabledBytes))),
            // yubikit treats exactly 0x01 as "locked".
            isConfigLocked: tags[Tag.configLock] == Data([0x01]),
            formFactor: tags[Tag.formFactor].flatMap(\.first).map(YubiKeyFormFactor.init(rawValue:)),
            // Three plain bytes (not BCD): 05 07 01 is 5.7.1.
            firmwareVersion: tags[Tag.firmwareVersion].flatMap { bytes in
                bytes.count == 3 ? FirmwareVersion(bytes[bytes.startIndex], bytes[bytes.startIndex + 1], bytes[bytes.startIndex + 2]) : nil
            },
            nfcSupported: tags[Tag.nfcSupported].map {
                YubiKeyCapability(rawValue: UInt16(truncatingIfNeeded: bigEndianInteger($0)))
            }
        )
    }

    /// Reads big-endian bytes as an unsigned integer, e.g. [0x01, 0x02] -> 0x0102.
    static func bigEndianInteger(_ bytes: Data) -> UInt64 {
        bytes.reduce(0) { ($0 << 8) | UInt64($1) }
    }

    // MARK: - Building

    /// Works out which applications to enable so that OpenPGP is on or off and
    /// the rest stay as they are. Throws if the key must not be changed.
    static func usbEnabled(settingOpenPGP enabled: Bool, in config: YubiKeyDeviceConfig) throws -> YubiKeyCapability {
        if config.isConfigLocked {
            throw ManagementProtocolError.configLocked
        }

        var newEnabled = config.usbEnabled
        if enabled {
            newEnabled.insert(.openPGP)
        } else {
            newEnabled.remove(.openPGP)
        }
        // Safety net: never leave the key with no smart card apps at all,
        // or we could never talk to it again to turn OpenPGP back on.
        if newEnabled.isDisjoint(with: .smartCardApplications) {
            throw ManagementProtocolError.wouldDisableSmartCardInterface
        }
        return newEnabled
    }

    /// Builds the data for WRITE CONFIG that sets which applications are
    /// enabled over USB, then reboots the key so the change takes effect.
    ///
    /// Layout: [total length] [0x03, 0x02, hi, lo] [0x0C, 0x00]
    /// This is what `ykman config usb --disable openpgp` sends.
    static func writeUSBEnabledPayload(_ enabled: YubiKeyCapability) -> Data {
        let tlvs = [
            Tag.usbEnabled, 0x02, UInt8(enabled.rawValue >> 8), UInt8(enabled.rawValue & 0xFF),
            Tag.reboot, 0x00,
        ]
        return Data([UInt8(tlvs.count)] + tlvs)
    }
}
