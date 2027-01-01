//
//  YubiKeyCardReader.swift
//  YubiGPG Toggle
//
//  The only file that talks to YubiKey hardware.
//
//  Every YubiKey with its smart card interface turned on shows up in macOS as
//  a smart card reader ("slot"). We use Apple's CryptoTokenKit framework to:
//    1. list those slots,
//    2. find out each YubiKey's serial number, model and whether OpenPGP is on,
//    3. write a new config to turn OpenPGP on or off.
//
//  This works inside the App Sandbox because the app has the
//  `com.apple.security.smartcard` entitlement (see YubiGPG Toggle.entitlements).
//
//  IMPORTANT, gpg compatibility: see the comment at the top of
//  OpenPGPProtocol.swift. In short, never select the Management applet on a
//  key whose OpenPGP applet is on, or gpg will break until scdaemon restarts.
//  The read path below is written around that rule.
//
//  If you need to check by hand what this code is doing, the equivalent
//  commands are:
//      ykman list
//      ykman --device <serial> info
//      ykman --device <serial> config usb --disable openpgp
//      ykman --device <serial> config usb --enable openpgp
//

import CryptoTokenKit
import Foundation

/// A YubiKey that is plugged in right now.
nonisolated struct ConnectedYubiKey: Equatable, Sendable, Identifiable {
    /// macOS's name for the smart card reader, e.g. "Yubico YubiKey OTP+FIDO+CCID 01".
    /// This changes when keys are plugged/unplugged, so never store it;
    /// always identify keys by `serial`.
    var slotName: String
    /// The serial number printed on the key and shown by `ykman list`.
    var serial: UInt32
    var isOpenPGPEnabled: Bool
    /// Read over the smart card, so it is known for every key.
    var firmwareVersion: FirmwareVersion?
    /// The model. Only known if we have read the key's Management applet in
    /// this session, which we only do while its OpenPGP is off.
    var deviceInfo: YubiKeyDeviceInfo?
    /// Where it is plugged in, or nil if we could not tell.
    var connection: USBConnection?

    var id: UInt32 { serial }
}

/// Things that can go wrong while talking to a YubiKey.
nonisolated enum YubiKeyCardReaderError: Error, CustomStringConvertible {
    case smartCardAccessUnavailable
    case keyNotConnected(serial: UInt32)
    case couldNotOpenCard(slotName: String)
    case commandFailed(command: String, statusWord: UInt16)
    case configLocked(serial: UInt32)
    case wouldDisableSmartCardInterface(serial: UInt32)
    case notAYubiKey(slotName: String)

    var description: String {
        switch self {
        case .smartCardAccessUnavailable:
            return "macOS refused smart card access (is the com.apple.security.smartcard entitlement present?)"
        case let .keyNotConnected(serial):
            return "YubiKey \(serial) is not plugged in"
        case let .couldNotOpenCard(slotName):
            return "Could not open a session with \"\(slotName)\""
        case let .commandFailed(command, statusWord):
            return String(format: "%@ failed with status 0x%04X", command, statusWord)
        case let .configLocked(serial):
            return "YubiKey \(serial) has a configuration lock code; this app cannot change it"
        case let .wouldDisableSmartCardInterface(serial):
            return "Refusing to change \(serial): it would turn off every smart card app, and the key would become unreachable"
        case let .notAYubiKey(slotName):
            return "\"\(slotName)\" does not look like a YubiKey with a serial number"
        }
    }
}

/// Talks to YubiKeys over CryptoTokenKit.
///
/// This is an `actor` so that only one conversation with the hardware happens
/// at a time. Two overlapping writes to the same YubiKey would be bad.
actor YubiKeyCardReader {

    /// Models learned from the Management applet, by serial, so we can still
    /// say what a key is after its OpenPGP has been turned on.
    private var deviceInfoBySerial: [UInt32: YubiKeyDeviceInfo] = [:]

    // MARK: - Reading

    /// Returns every plugged-in YubiKey we can read a serial number from,
    /// along with its model and where it is plugged in, when we can tell.
    ///
    /// Readers that are not YubiKeys (or that fail twice for any reason) are
    /// returned in `skipped` along with the error.
    func connectedKeys() async throws -> (keys: [ConnectedYubiKey], skipped: [(slotName: String, error: any Error)]) {
        guard let manager = TKSmartCardSlotManager.default else {
            throw YubiKeyCardReaderError.smartCardAccessUnavailable
        }
        var keys: [ConnectedYubiKey] = []
        var skipped: [(slotName: String, error: any Error)] = []
        for slotName in manager.slotNames {
            do {
                // Retry: a read can fail just because the key was briefly busy.
                keys.append(try await retryingOnce { try await readKey(slotName: slotName, manager: manager) })
            } catch {
                skipped.append((slotName, error))
            }
        }
        let usbDevices = USBDeviceScanner.yubiKeys()
        for index in keys.indices {
            keys[index].deviceInfo = deviceInfoBySerial[keys[index].serial]
            keys[index].connection = USBConnectionMatcher.connection(
                forSlotName: keys[index].slotName, firmware: keys[index].firmwareVersion, among: usbDevices
            )
        }
        return (keys, skipped)
    }

    /// Opens one reader and works out which YubiKey it is.
    ///
    /// Step 1: try the OpenPGP applet. If it answers, OpenPGP is ON, and its
    ///         application ID contains the serial number. This is safe while
    ///         gpg is using the key. We also ask it for the firmware version,
    ///         which is how we find the key in the USB device list.
    /// Step 2: if the OpenPGP applet is missing, OpenPGP is OFF, so gpg cannot
    ///         be using this key. Only then is it safe to ask the Management
    ///         applet for the serial number. It also tells us the model,
    ///         which we remember for when OpenPGP is back on.
    private func readKey(slotName: String, manager: TKSmartCardSlotManager) async throws -> ConnectedYubiKey {
        let key = try await withCardSession(slotName: slotName, manager: manager) { card in
            // Step 1
            if let serial = try Self.serialFromOpenPGPApplet(card) {
                return ConnectedYubiKey(
                    slotName: slotName, serial: serial, isOpenPGPEnabled: true,
                    firmwareVersion: Self.firmwareVersionFromOpenPGPApplet(card)
                )
            }
            // Step 2
            try Self.selectManagementApplication(card)
            let config = try Self.readConfig(card)
            guard let serial = config.serial else {
                throw YubiKeyCardReaderError.notAYubiKey(slotName: slotName)
            }
            return ConnectedYubiKey(
                slotName: slotName, serial: serial, isOpenPGPEnabled: config.isOpenPGPEnabled,
                firmwareVersion: config.firmwareVersion, deviceInfo: config.deviceInfo
            )
        }
        if let info = key.deviceInfo {
            deviceInfoBySerial[key.serial] = info
        }
        return key
    }

    // MARK: - Writing

    /// Turns the OpenPGP application on or off for one YubiKey.
    ///
    /// Only the OpenPGP bit is changed; every other application is left as it
    /// was. The YubiKey reboots afterwards (it disappears and reappears on USB
    /// for a second or two), which is normal and is also what `ykman` does.
    ///
    /// - Returns: `false` if the key was already in the requested state (nothing written).
    @discardableResult
    func setOpenPGP(enabled: Bool, serial: UInt32) async throws -> Bool {
        guard let manager = TKSmartCardSlotManager.default else {
            throw YubiKeyCardReaderError.smartCardAccessUnavailable
        }

        // Slot names shift around as keys come and go, so find the slot fresh
        // every time by serial number.
        let keys = try await connectedKeys().keys
        guard let key = keys.first(where: { $0.serial == serial }) else {
            throw YubiKeyCardReaderError.keyNotConnected(serial: serial)
        }
        if key.isOpenPGPEnabled == enabled {
            return false
        }

        // We read the Management config below anyway, so remember the model.
        var learnedInfo: YubiKeyDeviceInfo?
        defer {
            if let learnedInfo { deviceInfoBySerial[serial] = learnedInfo }
        }

        return try await withCardSession(slotName: key.slotName, manager: manager) { card in
            // Selecting Management here is fine even if gpg is using this key:
            // we are about to change it and reboot it anyway.
            try Self.selectManagementApplication(card)
            // Re-read inside the same session so we write based on the latest state.
            let config = try Self.readConfig(card)
            guard config.serial == serial else {
                // The slot now holds a different key (replugged in between). Try again later.
                throw YubiKeyCardReaderError.keyNotConnected(serial: serial)
            }
            learnedInfo = config.deviceInfo
            if config.isOpenPGPEnabled == enabled {
                return false
            }
            if config.isConfigLocked {
                throw YubiKeyCardReaderError.configLocked(serial: serial)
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
                throw YubiKeyCardReaderError.wouldDisableSmartCardInterface(serial: serial)
            }

            let payload = try ManagementProtocol.writeUSBEnabledPayload(newEnabled, reboot: true)
            let (statusWord, _) = try card.send(
                ins: ManagementProtocol.instructionWriteConfig, p1: 0, p2: 0, data: payload, le: nil
            )
            guard statusWord == ManagementProtocol.statusSuccess else {
                throw YubiKeyCardReaderError.commandFailed(command: "WRITE CONFIG", statusWord: statusWord)
            }
            return true
        }
    }

    // MARK: - Low-level helpers

    /// Opens a session with the card in `slotName`, runs `body`, and always
    /// closes the session afterwards.
    private func withCardSession<T>(
        slotName: String,
        manager: TKSmartCardSlotManager,
        _ body: (TKSmartCard) throws -> T
    ) async throws -> T {
        // CryptoTokenKit uses callbacks; wrap them so we can `await` them.
        let slot: TKSmartCardSlot? = await withCheckedContinuation { continuation in
            manager.getSlot(withName: slotName) { continuation.resume(returning: $0) }
        }
        guard let card = slot?.makeSmartCard() else {
            throw YubiKeyCardReaderError.couldNotOpenCard(slotName: slotName)
        }
        let opened: Bool = try await withCheckedThrowingContinuation { continuation in
            card.beginSession { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: success)
                }
            }
        }
        guard opened else {
            throw YubiKeyCardReaderError.couldNotOpenCard(slotName: slotName)
        }
        defer { card.endSession() }
        return try body(card)
    }

    /// Selects the OpenPGP applet and reads the serial from its application ID.
    /// Returns nil if the OpenPGP applet is not there (i.e. OpenPGP is disabled).
    private static func serialFromOpenPGPApplet(_ card: TKSmartCard) throws -> UInt32? {
        let (selectStatus, _) = try card.send(
            ins: ManagementProtocol.instructionSelect, p1: 0x04, p2: 0x00,
            data: OpenPGPProtocol.applicationIDPrefix, le: 0
        )
        if selectStatus != ManagementProtocol.statusSuccess {
            // 0x6A82 "not found" is the normal answer when OpenPGP is disabled.
            return nil
        }
        let (status, aid) = try card.send(
            ins: OpenPGPProtocol.instructionGetData,
            p1: UInt8(OpenPGPProtocol.dataObjectApplicationID >> 8),
            p2: UInt8(OpenPGPProtocol.dataObjectApplicationID & 0xFF),
            data: nil, le: 0
        )
        guard status == ManagementProtocol.statusSuccess else {
            throw YubiKeyCardReaderError.commandFailed(command: "GET DATA (OpenPGP AID)", statusWord: status)
        }
        return OpenPGPProtocol.yubiKeySerial(fromApplicationID: aid)
    }

    /// Asks the (already selected) OpenPGP applet for the firmware version.
    /// Nil if the key does not support it; that only costs us the location.
    private static func firmwareVersionFromOpenPGPApplet(_ card: TKSmartCard) -> FirmwareVersion? {
        guard let (status, response) = try? card.send(
            ins: OpenPGPProtocol.instructionGetFirmwareVersion, p1: 0, p2: 0, data: nil, le: 0
        ), status == ManagementProtocol.statusSuccess else {
            return nil
        }
        return OpenPGPProtocol.firmwareVersion(fromGetVersionResponse: response)
    }

    /// Sends SELECT for the Management applet.
    /// Read the warning at the top of this file before calling this.
    private static func selectManagementApplication(_ card: TKSmartCard) throws {
        let (statusWord, _) = try card.send(
            ins: ManagementProtocol.instructionSelect, p1: 0x04, p2: 0x00,
            data: ManagementProtocol.applicationID, le: 0
        )
        guard statusWord == ManagementProtocol.statusSuccess else {
            throw YubiKeyCardReaderError.commandFailed(command: "SELECT Management", statusWord: statusWord)
        }
    }

    /// Sends READ CONFIG and parses the answer.
    private static func readConfig(_ card: TKSmartCard) throws -> YubiKeyDeviceConfig {
        let (statusWord, response) = try card.send(
            ins: ManagementProtocol.instructionReadConfig, p1: 0, p2: 0, data: nil, le: 0
        )
        guard statusWord == ManagementProtocol.statusSuccess else {
            throw YubiKeyCardReaderError.commandFailed(command: "READ CONFIG", statusWord: statusWord)
        }
        return try ManagementProtocol.parseReadConfigResponse(response)
    }
}
