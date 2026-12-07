//
//  OpenPGPProtocol.swift
//  Cheese-Steak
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
//  This file only builds and parses bytes; it never talks to hardware.
//

import Foundation

nonisolated enum OpenPGPProtocol {

    /// The registered OpenPGP application ID prefix (RID + application).
    /// SELECT with this picks the OpenPGP applet. Same thing gpg sends.
    static let applicationIDPrefix = Data([0xD2, 0x76, 0x00, 0x01, 0x24, 0x01])

    /// GET DATA instruction, and the data object holding the full application ID.
    static let instructionGetData: UInt8 = 0xCA
    static let dataObjectApplicationID: UInt16 = 0x004F

    /// Status word returned when the applet does not exist or is disabled.
    static let statusFileNotFound: UInt16 = 0x6A82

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
}
