//
//  YubiKeyDeviceInfoTests.swift
//  YubiGPGToggleTests
//

import Foundation
import Testing

struct YubiKeyDeviceInfoTests {

    private func name(formFactor: UInt8, version: FirmwareVersion = FirmwareVersion(5, 7, 1), nfc: Bool = false) -> String {
        YubiKeyDeviceInfo(formFactor: YubiKeyFormFactor(rawValue: formFactor), firmwareVersion: version, hasNFC: nfc).modelName
    }

    @Test func namesTheYubiKey5Family() {
        #expect(name(formFactor: 0x01, nfc: true) == "YubiKey 5 NFC")
        #expect(name(formFactor: 0x01) == "YubiKey 5")
        #expect(name(formFactor: 0x02) == "YubiKey 5 Nano")
        #expect(name(formFactor: 0x03, nfc: true) == "YubiKey 5C NFC")
        #expect(name(formFactor: 0x03) == "YubiKey 5C")
        #expect(name(formFactor: 0x04) == "YubiKey 5C Nano")
        #expect(name(formFactor: 0x05) == "YubiKey 5Ci")
    }

    @Test func namesBioSecurityKeyAndFIPSModels() {
        #expect(name(formFactor: 0x06) == "YubiKey Bio")
        #expect(name(formFactor: 0x07) == "YubiKey C Bio")
        #expect(name(formFactor: 0x41, nfc: true) == "Security Key NFC")
        #expect(name(formFactor: 0x43, nfc: true) == "Security Key C NFC")
        #expect(name(formFactor: 0x83, nfc: true) == "YubiKey 5C NFC FIPS")
    }

    @Test func usesMajorFirmwareVersionAsSeries() {
        #expect(name(formFactor: 0x01, version: FirmwareVersion(4, 3, 7)) == "YubiKey 4")
    }

    @Test func unknownFormFactorStillNamesSeries() {
        #expect(name(formFactor: 0x00) == "YubiKey 5")
    }

    @Test func modelFromRealManagementResponses() throws {
        let nano = try ManagementProtocol.parseReadConfigResponse(ManagementProtocolTests().yubiKey5Nano)
        #expect(nano.formFactor?.shape == .usbANano)
        #expect(nano.firmwareVersion == FirmwareVersion(5, 4, 3))
        #expect(nano.deviceInfo?.modelName == "YubiKey 5 Nano")

        let cNano = try ManagementProtocol.parseReadConfigResponse(ManagementProtocolTests().yubiKey5CNano)
        #expect(cNano.formFactor?.shape == .usbCNano)
        #expect(cNano.firmwareVersion == FirmwareVersion(5, 7, 1))
        #expect(cNano.deviceInfo?.modelName == "YubiKey 5C Nano")
    }

    @Test func readsNFCSupportFromManagementResponse() throws {
        // USB_ENABLED 0x033F, FORM_FACTOR USB-C keychain, VERSION 5.7.1, NFC_SUPPORTED 0x023B.
        let config = try ManagementProtocol.parseReadConfigResponse(hexData("10" + "0302033f" + "040103" + "0503050701" + "0d02023b"))
        #expect(config.deviceInfo?.modelName == "YubiKey 5C NFC")
    }

    @Test func noDeviceInfoWithoutFirmwareVersion() throws {
        let config = try ManagementProtocol.parseReadConfigResponse(hexData("0d03020337020401ea82980a0100"))
        #expect(config.deviceInfo == nil)
    }

    @Test func firmwareVersionMatchesUSBBcdDevice() {
        // bcdDevice values seen in `ioreg -p IOUSB -l` for the two real keys.
        #expect(FirmwareVersion(bcdDevice: 0x0543) == FirmwareVersion(5, 4, 3))
        #expect(FirmwareVersion(bcdDevice: 1393) == FirmwareVersion(5, 7, 1))
        #expect(FirmwareVersion(5, 7, 1).bcdDevice == 0x0571)
        #expect(FirmwareVersion(5, 7, 1).description == "5.7.1")
    }

    @Test func deviceInfoSurvivesJSONRoundTrip() throws {
        let info = YubiKeyDeviceInfo(formFactor: YubiKeyFormFactor(rawValue: 0x04), firmwareVersion: FirmwareVersion(5, 7, 1), hasNFC: false)
        let decoded = try JSONDecoder().decode(YubiKeyDeviceInfo.self, from: JSONEncoder().encode(info))
        #expect(decoded == info)
    }
}
