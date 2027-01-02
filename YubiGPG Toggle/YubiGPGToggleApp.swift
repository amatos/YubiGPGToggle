//
//  YubiGPGToggleApp.swift
//  YubiGPG Toggle
//
//  App entry point. YubiGPG Toggle has:
//    - a menu bar icon with a short menu (MenuBarMenu.swift), and
//    - a main window with everything else (MainWindowView.swift), opened from
//      that menu with "Settings…".
//  There is no Dock icon (`LSUIElement` = YES in the target's build settings).
//  Closing the window does not quit the app; switching keeps running in the
//  background until you choose Quit from the menu bar.
//
//  What it does: keeps exactly one YubiKey's OpenPGP applet active.
//    - At the desk (primary key plugged in): primary key ON, laptop key OFF.
//    - Away (primary key not plugged in): laptop key ON.
//  See SwitchPolicy.swift for the exact rules and KeySwitcher.swift for how
//  and when they are applied.
//

import SwiftUI

@main
struct YubiGPGToggleApp: App {
    /// Identifier used to open the main window from the menu.
    static let mainWindowID = "main"
    /// Identifier used to open the About window from the menu.
    static let aboutWindowID = "about"
    /// Identifier used to open the Privacy Policy window from the menu.
    static let privacyWindowID = "privacy"
    /// Identifier used to open the Third-Party Software window from the About window.
    static let thirdPartyWindowID = "third-party"

    /// Created once when the app launches. Creating it starts monitoring
    /// immediately, even before you open the menu or the window.
    @State private var switcher = KeySwitcher()

    /// Finds and installs app updates.
    @State private var updater = AppUpdater()

    var body: some Scene {
        // The main window. `Window` (not `WindowGroup`) means there is only
        // ever one of it; opening it again just brings it forward.
        Window("YubiGPG Toggle", id: Self.mainWindowID) {
            MainWindowView(switcher: switcher)
        }
        // Do not open the window when the app launches (including at login).
        .defaultLaunchBehavior(.suppressed)

        // The About window: purpose, copyright and license (AboutView.swift).
        Window("About YubiGPG Toggle", id: Self.aboutWindowID) {
            AboutView()
        }
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .windowResizability(.contentSize)

        // The Privacy Policy window (PrivacyPolicyView.swift).
        Window("Privacy Policy", id: Self.privacyWindowID) {
            PrivacyPolicyView()
        }
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .windowResizability(.contentSize)

        // The Third-Party Software window (ThirdPartySoftwareView.swift).
        Window("Third-Party Software", id: Self.thirdPartyWindowID) {
            ThirdPartySoftwareView()
        }
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .windowResizability(.contentSize)

        MenuBarExtra {
            MenuBarMenu(switcher: switcher, updater: updater)
        } label: {
            Image(systemName: switcher.menuBarSymbolName)
        }
        // .menu = a standard macOS menu.
        .menuBarExtraStyle(.menu)
    }
}
