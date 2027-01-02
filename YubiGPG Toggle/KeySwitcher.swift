//
//  KeySwitcher.swift
//  YubiGPG Toggle
//
//  The "brain" of the app. It:
//    - remembers your choices (which key is the primary key, which is the laptop key,
//      whether automatic switching is on),
//    - notices when YubiKeys are plugged in or unplugged, and when the Mac wakes,
//    - asks SwitchPolicy what should change, and
//    - tells YubiKeyCardReader to make those changes.
//
//  The flow, every time something happens:
//
//    smart card reader list changes / Mac wakes / you change a setting
//        -> scheduleCheck()            waits a few seconds for things to settle
//        -> runCheck()                 reads every plugged-in YubiKey; if it is
//                                      skipped, tries again a few times
//        -> SwitchPolicy.plan(...)     decides what (if anything) to change
//        -> reader.setOpenPGP(...)     makes the change; the YubiKey reboots,
//                                      which changes the reader list, which runs
//                                      one more check that finds nothing to do.
//
//  Logs: everything this class logs also goes to the macOS unified log.
//  To watch it live in Terminal:
//      log stream --predicate 'subsystem == "cc.matos.YubiGPGToggle"' --level info
//

import AppKit
import CryptoTokenKit
import Foundation
import Observation
import ServiceManagement
import os

/// One line in the "Recent activity" list in the menu.
struct ActivityEntry: Identifiable {
    let id = UUID()
    let date: Date
    let message: String
    let isError: Bool
}

@Observable
final class KeySwitcher {

    // MARK: - Tunables

    /// How long to wait after the last change before checking the keys.
    /// A YubiKey takes a second or two to reboot after we change it, and
    /// plugging in a dock connects several devices one after another, so we
    /// let things settle instead of reacting to every single blip.
    static let settleDelay: Duration = .seconds(3)

    /// How long to wait before each new try after a skipped check. The list is
    /// short so that a key that never reads does not fill the activity list.
    static let skippedCheckRetryDelays: [Duration] = [.seconds(5), .seconds(15), .seconds(45)]

    /// How many lines to keep in the in-app activity list.
    static let maxActivityEntries = 50

    // MARK: - Settings (saved in UserDefaults)

    /// The keys under which settings are saved. Because the app is sandboxed,
    /// they live in ~/Library/Containers/cc.matos.YubiGPGToggle/.
    /// You can inspect or reset them with the commands below, but macOS may
    /// refuse unless your terminal app has been allowed to access other
    /// apps' data (System Settings > Privacy & Security). Easiest reset:
    /// pick "Not set" in the menu.
    ///     defaults read cc.matos.YubiGPGToggle
    ///     defaults delete cc.matos.YubiGPGToggle
    private enum DefaultsKey {
        static let primaryKeySerial = "primaryKeySerial"
        static let laptopKeySerial = "laptopKeySerial"
        static let automaticSwitching = "automaticSwitchingEnabled"
        static let knownSerials = "knownSerials"
        static let knownDeviceInfo = "knownDeviceInfo"
    }

    /// The "Preferred key" in the window, e.g. the one on your desk's dock.
    /// While it is plugged in, its OpenPGP is kept ON.
    var primaryKeySerial: UInt32? {
        didSet {
            saveSerial(primaryKeySerial, forKey: DefaultsKey.primaryKeySerial)
            log("Preferred key set to \(primaryKeySerial.map(String.init) ?? "none")")
            scheduleCheck(reason: "preferred key setting changed")
        }
    }

    /// The "Fallback key" in the window, e.g. the one that stays in the laptop.
    /// Its OpenPGP is OFF while the preferred key is plugged in, and ON otherwise.
    var laptopKeySerial: UInt32? {
        didSet {
            saveSerial(laptopKeySerial, forKey: DefaultsKey.laptopKeySerial)
            log("Fallback key set to \(laptopKeySerial.map(String.init) ?? "none")")
            scheduleCheck(reason: "fallback key setting changed")
        }
    }

    /// When false, the app only watches and reports; it changes nothing on its own.
    var isAutomaticSwitchingEnabled: Bool {
        didSet {
            defaults.set(isAutomaticSwitchingEnabled, forKey: DefaultsKey.automaticSwitching)
            log("Automatic switching \(isAutomaticSwitchingEnabled ? "resumed" : "paused")")
            if isAutomaticSwitchingEnabled {
                scheduleCheck(reason: "automatic switching resumed")
            }
        }
    }

    /// Every YubiKey serial we have ever seen, so you can pick a key in the
    /// menu even while it is unplugged.
    private(set) var knownSerials: [UInt32]

    /// The model of every key whose model we have ever learned, by serial.
    /// We can only read the model while a key's OpenPGP is off (see
    /// YubiKeyCardReader), so we keep it to show while OpenPGP is on.
    private(set) var knownDeviceInfo: [UInt32: YubiKeyDeviceInfo]

    // MARK: - Live state (shown in the menu)

    private(set) var connectedKeys: [ConnectedYubiKey] = []
    /// Whether the last check could not read a YubiKey that might be the primary key.
    private(set) var hasUnreadableYubiKey = false
    private(set) var location: Location = .notConfigured
    private(set) var activity: [ActivityEntry] = []
    private(set) var isChecking = false
    private(set) var lastCheck: Date?
    private(set) var isLaunchAtLoginEnabled = SMAppService.mainApp.status == .enabled

    /// The key or keys with OpenPGP on, whatever the rules say it should be.
    var keyInUse: KeyInUse {
        // Nothing has been read yet at launch, until the first check is done.
        if lastCheck == nil { return .notConfigured }
        return SwitchPolicy.keyInUse(
            primaryKeySerial: primaryKeySerial, laptopKeySerial: laptopKeySerial,
            connected: connectedKeys.map { ObservedKey(serial: $0.serial, isOpenPGPEnabled: $0.isOpenPGPEnabled) },
            hasUnreadableYubiKey: hasUnreadableYubiKey
        )
    }

    /// The SF Symbol shown in the menu bar.
    var menuBarSymbolName: String {
        if !isAutomaticSwitchingEnabled { return "pause.circle" }
        switch location {
        case .atDesk: return "key"
        case .away: return "key.horizontal"
        case .notConfigured: return "questionmark.key.filled"
        }
    }

    // MARK: - Private

    private let reader = YubiKeyCardReader()
    private let defaults = UserDefaults.standard
    private let logger = Logger(subsystem: "cc.matos.YubiGPGToggle", category: "KeySwitcher")

    /// The check that is waiting for things to settle, or to try again after a
    /// skipped check (see `scheduleCheck`).
    private var pendingCheck: Task<Void, Never>?
    /// Set when something changes while a check is already running, so we
    /// run one more check afterwards instead of two at once.
    private var checkRequestedWhileBusy = false

    /// Keeps the "reader list changed" observation alive.
    private var slotNamesObservation: NSKeyValueObservation?
    /// Keeps the "Mac woke up" observation alive.
    private var wakeObserver: NSObjectProtocol?
    /// Keeps the "app became active" observation alive.
    private var activeObserver: NSObjectProtocol?

    // MARK: - Setup

    /// - Parameter startMonitoring: pass `false` for SwiftUI previews so the
    ///   preview never touches real hardware.
    init(startMonitoring: Bool = true) {
        // Load saved settings. (didSet does not run during init, which is what we want.)
        primaryKeySerial = UserDefaults.standard.serial(forKey: DefaultsKey.primaryKeySerial)
        laptopKeySerial = UserDefaults.standard.serial(forKey: DefaultsKey.laptopKeySerial)
        // Automatic switching defaults to ON the first time the app runs.
        isAutomaticSwitchingEnabled = UserDefaults.standard.object(forKey: DefaultsKey.automaticSwitching) as? Bool ?? true
        knownSerials = UserDefaults.standard.serials(forKey: DefaultsKey.knownSerials)
        knownDeviceInfo = Self.loadDeviceInfo(from: .standard)

        if startMonitoring {
            self.startMonitoring()
        }
    }

    /// Starts watching for YubiKeys coming and going, and for the Mac waking up.
    private func startMonitoring() {
        log("YubiGPG Toggle started")

        // 1. Smart card readers appearing/disappearing. Each YubiKey is a reader,
        //    so this fires whenever one is plugged in, unplugged, or reboots.
        if let manager = TKSmartCardSlotManager.default {
            slotNamesObservation = manager.observe(\.slotNames, options: [.new]) { [weak self] _, _ in
                // KVO calls us on a background thread; hop to the main thread.
                Task { @MainActor [weak self] in
                    self?.scheduleCheck(reason: "smart card readers changed")
                }
            }
        } else {
            log("Cannot access smart cards. Is the com.apple.security.smartcard entitlement missing?", isError: true)
        }

        // 2. Waking from sleep. You might have docked or undocked while the lid
        //    was closed, so always take a fresh look.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleCheck(reason: "Mac woke from sleep")
            }
        }

        // 3. Coming back to the app, maybe from approving it in System Settings.
        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshLaunchAtLogin()
            }
        }

        // 4. And once right now, at launch.
        scheduleCheck(reason: "app launched")
    }

    // MARK: - Checking

    /// Asks for a check after things settle. Calling this many times in a row
    /// (e.g. while a dock connects) results in just one check. A skipped check is
    /// tried again a few times, unless another check is asked for first.
    func scheduleCheck(reason: String) {
        logger.info("Check requested: \(reason, privacy: .public)")
        pendingCheck?.cancel()
        pendingCheck = Task {
            await runUntilDone(delays: [Self.settleDelay] + Self.skippedCheckRetryDelays) {
                await runCheck(reason: reason)
            }
        }
    }

    /// Reads all keys and, if automatic switching is on, applies whatever
    /// SwitchPolicy says should change.
    /// - Returns: `false` if the check was skipped because of an unreadable key.
    @discardableResult
    private func runCheck(reason: String) async -> Bool {
        // Never run two checks at the same time.
        if isChecking {
            checkRequestedWhileBusy = true
            return true
        }
        isChecking = true
        defer {
            isChecking = false
            lastCheck = Date()
            if checkRequestedWhileBusy {
                checkRequestedWhileBusy = false
                scheduleCheck(reason: "something changed during the previous check")
            }
        }

        // Read what is plugged in.
        let keys: [ConnectedYubiKey]
        var hasUnreadableYubiKey = false
        do {
            let result = try await reader.connectedKeys()
            keys = result.keys
            for (slotName, error) in result.skipped {
                if slotName.localizedCaseInsensitiveContains("YubiKey") {
                    if SwitchPolicy.couldBePrimaryKey(afterReadError: error) {
                        hasUnreadableYubiKey = true
                    }
                    log("Could not read \"\(slotName)\": \(error)", isError: true)
                } else {
                    logger.info("Skipped reader \"\(slotName, privacy: .public)\": \(error, privacy: .public)")
                }
            }
        } catch {
            log("Could not read YubiKeys: \(error)", isError: true)
            self.hasUnreadableYubiKey = true // No key could be read, so the status must not say none is in use.
            return true // No smart card access at all; trying again would not help.
        }
        self.hasUnreadableYubiKey = hasUnreadableYubiKey
        rememberSerials(keys.map(\.serial))
        rememberDeviceInfo(from: keys)
        connectedKeys = keys
            .map { key in
                var key = key
                key.deviceInfo = key.deviceInfo ?? knownDeviceInfo[key.serial]
                return key
            }
            .sorted { $0.serial < $1.serial }

        // Unified log only (not the in-app list, which would fill up with these).
        let summary = connectedKeys
            .map {
                "\($0.serial) (\($0.deviceInfo?.modelName ?? "unknown model"), "
                    + "\($0.connection?.description ?? "unknown port")) OpenPGP \($0.isOpenPGPEnabled ? "on" : "off")"
            }
            .joined(separator: ", ")
        logger.info("Check (\(reason, privacy: .public)) found: \(summary.isEmpty ? "no YubiKeys" : summary, privacy: .public)")

        let observed = keys.map { ObservedKey(serial: $0.serial, isOpenPGPEnabled: $0.isOpenPGPEnabled) }
        guard SwitchPolicy.canDecide(
            primaryKeySerial: primaryKeySerial, laptopKeySerial: laptopKeySerial, connected: observed,
            hasUnreadableYubiKey: hasUnreadableYubiKey
        ) else {
            log("Skipped switching: the unreadable YubiKey could be the preferred key. If it is not, unplug it.", isError: true)
            return false
        }
        let newLocation = SwitchPolicy.location(
            primaryKeySerial: primaryKeySerial, laptopKeySerial: laptopKeySerial, connected: observed
        )
        if newLocation != location {
            log("\(Self.describe(newLocation)) (\(reason))")
            location = newLocation
        }

        guard isAutomaticSwitchingEnabled else { return true }

        // Decide and act.
        let actions = SwitchPolicy.plan(
            primaryKeySerial: primaryKeySerial, laptopKeySerial: laptopKeySerial, connected: observed
        )
        await runUntilFailure(actions) { await perform($0) }
        return true
    }

    /// Carries out one planned change and logs the result.
    /// - Returns: `false` if it failed.
    @discardableResult
    private func perform(_ action: PlannedAction) async -> Bool {
        switch action {
        case let .setOpenPGP(serial, enabled):
            do {
                let changed = try await reader.setOpenPGP(enabled: enabled, serial: serial)
                if changed {
                    log("\(enabled ? "Enabled" : "Disabled") OpenPGP on \(serial)")
                }
                return true
            } catch {
                log("Failed to \(enabled ? "enable" : "disable") OpenPGP on \(serial): \(error)", isError: true)
                return false
            }
        }
    }

    // MARK: - Manual actions (from the menu)

    /// Turns OpenPGP on or off by hand. Only offered while automatic switching
    /// is paused; otherwise the next check would immediately undo it.
    func manuallySetOpenPGP(serial: UInt32, enabled: Bool) {
        let change = startIfIdle(self, \.isChecking, settleDelay: Self.settleDelay) { [self] in
            log("Manual: \(enabled ? "enable" : "disable") OpenPGP on \(serial)")
            await perform(.setOpenPGP(serial: serial, enabled: enabled))
        }
        guard let change else { return }
        Task {
            await change.value
            await runCheck(reason: "manual change")
        }
    }

    /// Turns "start at login" on or off using macOS's built-in login items
    /// (System Settings > General > Login Items).
    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            log("Could not change launch at login: \(error)", isError: true)
        }
        refreshLaunchAtLogin()
        let status = SMAppService.mainApp.status
        if let message = launchAtLoginMessage(requested: enabled, status: status) {
            log(message, isError: status == .requiresApproval)
        }
    }

    /// Picks up changes made in System Settings.
    private func refreshLaunchAtLogin() {
        isLaunchAtLoginEnabled = SMAppService.mainApp.status == .enabled
    }

    // MARK: - Helpers

    /// Adds a line to the in-app activity list and to the macOS unified log.
    private func log(_ message: String, isError: Bool = false) {
        if isError {
            logger.error("\(message, privacy: .public)")
        } else {
            logger.notice("\(message, privacy: .public)")
        }
        activity.insert(ActivityEntry(date: Date(), message: message, isError: isError), at: 0)
        if activity.count > Self.maxActivityEntries {
            activity.removeLast(activity.count - Self.maxActivityEntries)
        }
    }

    private func rememberSerials(_ serials: [UInt32]) {
        let merged = Set(knownSerials).union(serials).sorted()
        guard merged != knownSerials else { return }
        knownSerials = merged
        defaults.set(merged.map(Int.init), forKey: DefaultsKey.knownSerials)
    }

    private func rememberDeviceInfo(from keys: [ConnectedYubiKey]) {
        var merged = knownDeviceInfo
        for key in keys {
            if let info = key.deviceInfo { merged[key.serial] = info }
        }
        guard merged != knownDeviceInfo else { return }
        knownDeviceInfo = merged
        // JSON keys must be strings, so store as ["13125942": info].
        let bySerialString = Dictionary(uniqueKeysWithValues: merged.map { (String($0.key), $0.value) })
        if let data = try? JSONEncoder().encode(bySerialString) {
            defaults.set(data, forKey: DefaultsKey.knownDeviceInfo)
        }
    }

    private static func loadDeviceInfo(from defaults: UserDefaults) -> [UInt32: YubiKeyDeviceInfo] {
        guard let data = defaults.data(forKey: DefaultsKey.knownDeviceInfo),
              let bySerialString = try? JSONDecoder().decode([String: YubiKeyDeviceInfo].self, from: data) else {
            return [:]
        }
        return Dictionary(uniqueKeysWithValues: bySerialString.compactMap { key, value in
            UInt32(key).map { ($0, value) }
        })
    }

    private func saveSerial(_ serial: UInt32?, forKey key: String) {
        if let serial {
            defaults.set(Int(serial), forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    static func describe(_ location: Location) -> String {
        switch location {
        case .atDesk: return "Preferred key plugged in"
        case .away: return "Preferred key not plugged in"
        case .notConfigured: return "Not set up"
        }
    }

    static func describe(_ keyInUse: KeyInUse) -> String {
        switch keyInUse {
        case .primary: return "Using preferred key"
        case .laptop: return "Using fallback key"
        case .other: return "Using another key"
        case let .several(serials): return "\(serials.count) keys active"
        case .noKey: return "No key in use"
        case .unknown: return "Can't tell which key is in use"
        case .notConfigured: return "Not set up"
        }
    }
}
