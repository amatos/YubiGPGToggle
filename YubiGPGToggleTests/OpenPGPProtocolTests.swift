//
//  OpenPGPProtocolTests.swift
//  YubiGPGToggleTests
//

import Foundation
import Testing

struct OpenPGPProtocolTests {

    @Test func readsSerialFromRealApplicationIDs() {
        // Captured with GET DATA 0x4F from the two real YubiKeys.
        #expect(OpenPGPProtocol.yubiKeySerial(fromApplicationID: hexData("d2760001240103040006321460720000")) == 32_146_072)
        #expect(OpenPGPProtocol.yubiKeySerial(fromApplicationID: hexData("d2760001240103040006131259420000")) == 13_125_942)
    }

    @Test func rejectsNonYubicoManufacturer() {
        // Manufacturer 0x0005 (ZeitControl) instead of 0x0006 (Yubico).
        #expect(OpenPGPProtocol.yubiKeySerial(fromApplicationID: hexData("d2760001240103040005321460720000")) == nil)
    }

    @Test func rejectsWrongLength() {
        #expect(OpenPGPProtocol.yubiKeySerial(fromApplicationID: hexData("d27600012401030400063214607200")) == nil)
    }

    @Test func rejectsNonOpenPGPPrefix() {
        #expect(OpenPGPProtocol.yubiKeySerial(fromApplicationID: hexData("a0000005274711170006321460720000")) == nil)
    }

    @Test func rejectsNonDecimalSerial() {
        #expect(OpenPGPProtocol.yubiKeySerial(fromApplicationID: hexData("d27600012401030400063214607a0000")) == nil)
    }
}

/// nil means "OpenPGP is off, safe to select Management", so every other
/// failure has to throw. Otherwise gpg can get stuck on "Card error".
struct OpenPGPReadSerialTests {

    /// Plays a card that answers SELECT and GET DATA with the given replies.
    private func readSerial(select: UInt16, getData: UInt16 = 0x9000, aid: String = "") throws -> UInt32? {
        try OpenPGPProtocol.readSerial { ins, _, _, _ in
            ins == ManagementProtocol.instructionSelect ? (select, Data()) : (getData, hexData(aid))
        }
    }

    @Test func returnsSerialWhenOpenPGPIsOn() throws {
        #expect(try readSerial(select: 0x9000, aid: "d2760001240103040006321460720000") == 32_146_072)
    }

    @Test func appletNotFoundMeansOpenPGPIsOff() throws {
        #expect(try readSerial(select: 0x6A82) == nil)
    }

    @Test(arguments: [0x6285, 0x6982, 0x6F00] as [UInt16])
    func otherSelectErrorsThrow(status: UInt16) {
        #expect(throws: OpenPGPProtocolError.commandFailed(command: "SELECT OpenPGP", statusWord: status)) {
            try readSerial(select: status)
        }
    }

    @Test func failedGetDataThrows() {
        #expect(throws: OpenPGPProtocolError.commandFailed(command: "GET DATA (OpenPGP AID)", statusWord: 0x6A82)) {
            try readSerial(select: 0x9000, getData: 0x6A82)
        }
    }

    @Test func serialFromAnotherMakerThrows() {
        #expect(throws: OpenPGPProtocolError.unreadableSerial) {
            try readSerial(select: 0x9000, aid: "d2760001240103040005321460720000")
        }
    }
}

struct OpenPGPFirmwareVersionTests {

    @Test func parsesBCDVersion() {
        #expect(OpenPGPProtocol.firmwareVersion(fromGetVersionResponse: hexData("050701")) == FirmwareVersion(5, 7, 1))
        #expect(OpenPGPProtocol.firmwareVersion(fromGetVersionResponse: hexData("050403")) == FirmwareVersion(5, 4, 3))
        // BCD: 0x10 is ten.
        #expect(OpenPGPProtocol.firmwareVersion(fromGetVersionResponse: hexData("050210")) == FirmwareVersion(5, 2, 10))
    }

    @Test func rejectsBadVersionResponses() {
        #expect(OpenPGPProtocol.firmwareVersion(fromGetVersionResponse: hexData("0507")) == nil)
        #expect(OpenPGPProtocol.firmwareVersion(fromGetVersionResponse: hexData("05070a")) == nil)
    }
}
