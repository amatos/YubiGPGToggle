//
//  OpenPGPProtocolTests.swift
//  CheeseSteakTests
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
