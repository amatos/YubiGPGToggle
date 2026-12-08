//
//  USBConnectionTests.swift
//  YubiGPGToggleTests
//

import Foundation
import Testing

struct USBConnectionTests {

    /// The real setup: 5 Nano (5.4.3) on the dock, 5C Nano (5.7.1) in the Mac,
    /// both with the same USB product name.
    let devices = [
        USBYubiKeyDevice(productName: "YubiKey OTP+FIDO+CCID", bcdDevice: 0x0543, connection: .hub),
        USBYubiKeyDevice(productName: "YubiKey OTP+FIDO+CCID", bcdDevice: 0x0571, connection: .macPort),
    ]

    @Test func matchesIdenticallyNamedKeysByFirmware() {
        #expect(USBConnectionMatcher.connection(
            forSlotName: "Yubico YubiKey OTP+FIDO+CCID", firmware: FirmwareVersion(5, 4, 3), among: devices
        ) == .hub)
        #expect(USBConnectionMatcher.connection(
            forSlotName: "Yubico YubiKey OTP+FIDO+CCID 01", firmware: FirmwareVersion(5, 7, 1), among: devices
        ) == .macPort)
    }

    @Test func unknownWhenAmbiguous() {
        #expect(USBConnectionMatcher.connection(
            forSlotName: "Yubico YubiKey OTP+FIDO+CCID", firmware: nil, among: devices
        ) == nil)
        let sameFirmware = devices.map { USBYubiKeyDevice(productName: $0.productName, bcdDevice: 0x0571, connection: $0.connection) }
        #expect(USBConnectionMatcher.connection(
            forSlotName: "Yubico YubiKey OTP+FIDO+CCID", firmware: FirmwareVersion(5, 7, 1), among: sameFirmware
        ) == nil)
    }

    @Test func ambiguousButSamePlaceIsStillKnown() {
        let bothOnHub = devices.map { USBYubiKeyDevice(productName: $0.productName, bcdDevice: 0x0571, connection: .hub) }
        #expect(USBConnectionMatcher.connection(
            forSlotName: "Yubico YubiKey OTP+FIDO+CCID", firmware: FirmwareVersion(5, 7, 1), among: bothOnHub
        ) == .hub)
    }

    @Test func singleNameMatchNeedsNoFirmware() {
        let mixed = [
            USBYubiKeyDevice(productName: "YubiKey OTP+FIDO+CCID", bcdDevice: 0x0543, connection: .hub),
            USBYubiKeyDevice(productName: "YubiKey FIDO+CCID", bcdDevice: 0x0571, connection: .macPort),
        ]
        #expect(USBConnectionMatcher.connection(
            forSlotName: "Yubico YubiKey FIDO+CCID", firmware: nil, among: mixed
        ) == .macPort)
    }

    @Test func noMatchWhenNotInUSBList() {
        #expect(USBConnectionMatcher.connection(
            forSlotName: "Some Other Reader", firmware: FirmwareVersion(5, 4, 3), among: devices
        ) == nil)
    }

    @Test func slotNameMatching() {
        #expect(USBConnectionMatcher.slotName("Yubico YubiKey OTP+FIDO+CCID 01", matchesProductName: "YubiKey OTP+FIDO+CCID"))
        #expect(USBConnectionMatcher.slotName("YubiKey OTP+FIDO+CCID", matchesProductName: "YubiKey OTP+FIDO+CCID"))
        #expect(!USBConnectionMatcher.slotName("Yubico YubiKey OTP+FIDO+CCID", matchesProductName: "YubiKey FIDO+CCID"))
        #expect(!USBConnectionMatcher.slotName("Yubico YubiKey OTP+FIDO+CCIDX", matchesProductName: "YubiKey OTP+FIDO+CCID"))
    }

    @Test func recognisesBuiltInControllers() {
        #expect(USBConnectionMatcher.isBuiltInController(className: "AppleT8132USBXHCI"))
        #expect(USBConnectionMatcher.isBuiltInController(className: "AppleT6000USBXHCI"))
        #expect(!USBConnectionMatcher.isBuiltInController(className: "AppleUSBXHCIFL1100"))
        #expect(!USBConnectionMatcher.isBuiltInController(className: ""))
    }

    @Test func descriptions() {
        #expect(USBConnection.macPort.description == "In the Mac")
        #expect(USBConnection.hub.description == "Via a hub or dock")
        #expect(USBConnection.usbPort.description == "In a USB port")
    }
}
