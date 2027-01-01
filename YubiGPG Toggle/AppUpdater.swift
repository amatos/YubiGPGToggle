//
//  AppUpdater.swift
//  YubiGPG Toggle
//
//  Finds and installs app updates with Sparkle (https://sparkle-project.org).
//  Sparkle's settings are in Info.plist, and Sparkle shows its own windows.
//
//  The app has no Dock icon, so the window for an automatic check can open
//  behind other windows. To make it easy to find, `availableVersion` adds a
//  line to the menu (MenuBarMenu.swift) while an update is waiting.
//

import Observation
import Sparkle

@Observable
final class AppUpdater: NSObject, SPUStandardUserDriverDelegate {

    /// The version Sparkle is offering right now, or nil if there is none.
    private(set) var availableVersion: String?

    @ObservationIgnored private var controller: SPUStandardUpdaterController!

    override init() {
        super.init()
        controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
    }

    /// Checks for an update, or brings the update window to the front if it is already open.
    func checkForUpdates() {
        controller.updater.checkForUpdates()
    }

    // MARK: - SPUStandardUserDriverDelegate

    /// Tells Sparkle that the app shows its own reminder: the menu line.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        availableVersion = update.displayVersionString
    }

    /// Called when the user installs, skips or postpones the update.
    func standardUserDriverWillFinishUpdateSession() {
        availableVersion = nil
    }
}
