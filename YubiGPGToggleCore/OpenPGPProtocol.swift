//
//  OpenPGPProtocol.swift
//  YubiGPG Toggle
//
//  Just enough of the OpenPGP card protocol to learn a YubiKey's serial
//  number WITHOUT disturbing gpg.
//
//  WHY THIS EXISTS (learned the hard way, see README "gpg gotchas"):
//  gpg's scdaemon keeps the OpenPGP applet selected on the card. If any other
//  program selects a different applet on that card (for example the
//  Management applet, which is where the serial number normally lives),
//  scdaemon starts failing with "Card error" until it is restarted.
//  Selecting the OpenPGP applet again does NOT upset scdaemon, so when a key
//  has OpenPGP enabled we read its serial from the OpenPGP applet instead.
//
//  This file never talks to hardware itself; `readSerial` is given a way to
//  send commands, so the tests can play the part of the card.
//

import Foundation

/// Errors raised while reading the serial from the OpenPGP applet.
nonisolated enum OpenPGPProtocolError: Error, Equatable, CustomStringConvertible {
    case commandFailed(command: String, statusWord: UInt16)
    case unreadableSerial

    var description: String {
        switch self {
        case let .commandFailed(command, statusWord):
            return String(format: "%@ failed with status 0x%04X", command, statusWord)
        case .unreadableSerial:
            return "OpenPGP card does not have a YubiKey serial number"
        }
    }
}

nonisolated enum OpenPGPProtocol {

    /// The registered OpenPGP application ID prefix (RID + application).
    /// SELECT with this picks the OpenPGP applet. Same thing gpg sends.
    static let applicationIDPrefix = Data([0xD2, 0x76, 0x00, 0x01, 0x24, 0x01])

    /// GET DATA instruction, and the data object holding the full application ID.
    static let instructionGetData: UInt8 = 0xCA
    static let dataObjectApplicationID: UInt16 = 0x004F

    /// Yubico's own GET VERSION instruction on its OpenPGP applet. Returns the
    /// YubiKey firmware version without leaving the OpenPGP applet, so it is
    /// as safe to send as GET DATA. (yubikey-manager: `yubikit/openpgp.py`.)
    static let instructionGetFirmwareVersion: UInt8 = 0xF1

    /// Status word returned when the applet does not exist or is disabled.
    static let statusFileNotFound: UInt16 = 0x6A82

    /// Selects the OpenPGP applet and reads the serial from its application ID.
    /// Returns nil only if the OpenPGP applet is not there (i.e. OpenPGP is disabled).
    /// Anything else throws, because nil means "safe to select Management".
    static func readSerial(
        send: (_ ins: UInt8, _ p1: UInt8, _ p2: UInt8, _ data: Data?) throws -> (sw: UInt16, response: Data)
    ) throws -> UInt32? {
        let (selectStatus, _) = try send(ManagementProtocol.instructionSelect, 0x04, 0x00, applicationIDPrefix)
        if selectStatus == statusFileNotFound {
            return nil
        }
        guard selectStatus == ManagementProtocol.statusSuccess else {
            throw OpenPGPProtocolError.commandFailed(command: "SELECT OpenPGP", statusWord: selectStatus)
        }
        let (status, aid) = try send(
            instructionGetData, UInt8(dataObjectApplicationID >> 8), UInt8(dataObjectApplicationID & 0xFF), nil
        )
        guard status == ManagementProtocol.statusSuccess else {
            throw OpenPGPProtocolError.commandFailed(command: "GET DATA (OpenPGP AID)", statusWord: status)
        }
        guard let serial = yubiKeySerial(fromApplicationID: aid) else {
            throw OpenPGPProtocolError.unreadableSerial
        }
        return serial
    }

    /// Pulls the card serial number out of a full 16-byte OpenPGP application ID.
    ///
    /// The ID looks like:  D2 76 00 01 24 01 | 03 04 | 00 06 | 32 14 60 72 | 00 00
    ///                     prefix              version manuf.  serial        RFU
    /// Yubico (manufacturer 0x0006) stores the serial as decimal digits
    /// (BCD), so the bytes 32 14 60 72 mean serial 32146072, the same number
    /// `ykman list` prints. This is also the "Serial number" in `gpg --card-status`.
    ///
    /// Returns nil if the ID is the wrong length, not from Yubico, or not BCD.
    static func yubiKeySerial(fromApplicationID aid: Data) -> UInt32? {
        let bytes = Array(aid)
        guard bytes.count == 16,
              Data(bytes[0..<6]) == applicationIDPrefix,
              bytes[8] == 0x00, bytes[9] == 0x06 else {
            return nil
        }
        // Turn each byte into two hex characters, e.g. 0x32 -> "32".
        let digits = bytes[10..<14].map { String(format: "%02X", $0) }.joined()
        // BCD only ever contains 0-9; if we see A-F it isn't a BCD serial.
        guard digits.allSatisfy(\.isNumber) else { return nil }
        return UInt32(digits)
    }

    /// Parses the answer to GET VERSION: three BCD bytes, e.g. 05 07 01 = 5.7.1.
    static func firmwareVersion(fromGetVersionResponse response: Data) -> FirmwareVersion? {
        let bytes = Array(response)
        guard bytes.count == 3 else { return nil }
        var parts: [UInt8] = []
        for byte in bytes {
            let high = byte >> 4, low = byte & 0x0F
            guard high < 10, low < 10 else { return nil }
            parts.append(high * 10 + low)
        }
        return FirmwareVersion(parts[0], parts[1], parts[2])
    }
}
