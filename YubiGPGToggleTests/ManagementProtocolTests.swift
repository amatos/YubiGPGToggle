//
//  ManagementProtocolTests.swift
//  YubiGPGToggleTests
//
//  The sample responses below were captured from real YubiKeys
//  (READ CONFIG, page 0) while building this app.
//

import Foundation
import Testing

/// Turns "0a0b" into Data([0x0a, 0x0b]) so test data stays readable.
func hexData(_ hex: String) -> Data {
    var data = Data()
    var index = hex.startIndex
    while index < hex.endIndex {
        let next = hex.index(index, offsetBy: 2)
        data.append(UInt8(hex[index..<next], radix: 16)!)
        index = next
    }
    return data
}

struct ManagementProtocolTests {

    /// YubiKey 5 Nano (USB-A), firmware 5.4.3, serial 13125942, everything enabled.
    let yubiKey5Nano = hexData(
        "260102033f0302033b020400c8493604010205030504030602000007010f0801000a01000f0100"
    )

    /// YubiKey 5C Nano, firmware 5.7.1, serial 32146072, everything enabled.
    /// (Newer firmware: has extra tags and a "more data" flag; we only need page 0.)
    let yubiKey5CNano = hexData(
        "330102033f0302033f020401ea829804010405030507010602000007010f0801000a01000f010020030000002103000000100101"
    )

    @Test func parsesSerialAndEnabledApplicationsFromFirmware543() throws {
        let config = try ManagementProtocol.parseReadConfigResponse(yubiKey5Nano)
        #expect(config.serial == 13_125_942)
        #expect(config.usbEnabled.rawValue == 0x033B)
        #expect(config.usbSupported?.rawValue == 0x033F)
        #expect(config.isOpenPGPEnabled)
        #expect(!config.isConfigLocked)
    }

    @Test func parsesSerialAndEnabledApplicationsFromFirmware571() throws {
        let config = try ManagementProtocol.parseReadConfigResponse(yubiKey5CNano)
        #expect(config.serial == 32_146_072)
        #expect(config.usbEnabled.rawValue == 0x033F)
        #expect(config.isOpenPGPEnabled)
        #expect(!config.isConfigLocked)
    }

    @Test func detectsOpenPGPDisabled() throws {
        // Same as the 5.7.1 key but USB_ENABLED = 0x0337 (OpenPGP bit 0x08 cleared),
        // which is what the real key reported after this app disabled OpenPGP.
        let response = hexData("0d03020337020401ea82980a0100")
        let config = try ManagementProtocol.parseReadConfigResponse(response)
        #expect(config.usbEnabled.rawValue == 0x0337)
        #expect(!config.isOpenPGPEnabled)
    }

    @Test func detectsConfigLock() throws {
        let response = hexData("07030202080a0101")
        let config = try ManagementProtocol.parseReadConfigResponse(response)
        #expect(config.isConfigLocked)
    }

    @Test func rejectsEmptyResponse() {
        #expect(throws: ManagementProtocolError.responseTooShort) {
            try ManagementProtocol.parseReadConfigResponse(Data())
        }
    }

    @Test func rejectsWrongLengthByte() {
        #expect(throws: ManagementProtocolError.lengthMismatch(declared: 9, actual: 4)) {
            try ManagementProtocol.parseReadConfigResponse(hexData("0903020208"))
        }
    }

    @Test func rejectsTruncatedTLV() {
        // Says the value is 2 bytes long but only 1 byte follows.
        #expect(throws: ManagementProtocolError.truncatedTLV(atOffset: 0)) {
            try ManagementProtocol.parseReadConfigResponse(hexData("03030202"))
        }
    }

    @Test func rejectsResponseWithoutEnabledApplications() {
        #expect(throws: ManagementProtocolError.missingTag(ManagementProtocol.Tag.usbEnabled)) {
            try ManagementProtocol.parseReadConfigResponse(hexData("0302010a"))
        }
    }

    @Test func buildsSameWritePayloadAsYkman() throws {
        // `ykman config usb --disable openpgp` on a key with 0x033F enabled sends:
        //   06            total length
        //   03 02 03 37   USB_ENABLED = 0x0337
        //   0c 00         REBOOT
        var enabled = YubiKeyCapability(rawValue: 0x033F)
        enabled.remove(.openPGP)
        let payload = try ManagementProtocol.writeUSBEnabledPayload(enabled)
        #expect(payload == hexData("06030203370c00"))
    }

    @Test func buildsWritePayloadWithoutReboot() throws {
        let payload = try ManagementProtocol.writeUSBEnabledPayload(YubiKeyCapability(rawValue: 0x033F), reboot: false)
        #expect(payload == hexData("040302033f"))
    }

    @Test func smartCardApplicationsSetIncludesOpenPGP() {
        #expect(YubiKeyCapability.smartCardApplications.contains(.openPGP))
        // Turning off just OpenPGP on a typical key still leaves PIV/OATH, so the
        // key stays reachable.
        var enabled = YubiKeyCapability(rawValue: 0x033F)
        enabled.remove(.openPGP)
        #expect(!enabled.isDisjoint(with: .smartCardApplications))
    }
}
