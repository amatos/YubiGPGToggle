//
//  MenuBarMenu.swift
//  YubiGPG Toggle
//
//  The short menu that drops down from the menu bar icon. Everything else
//  lives in the main window (MainWindowView.swift).
//

import SwiftUI

struct MenuBarMenu: View {
    @Bindable var switcher: KeySwitcher

    /// SwiftUI's way to open a window declared in YubiGPGToggleApp.
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        // Plain text in a menu shows as a greyed-out, non-clickable line.
        Text(KeySwitcher.describe(switcher.location))
        if !switcher.isAutomaticSwitchingEnabled {
            Text("Automatic switching paused")
        }

        Divider()

        // Shows a checkmark when on.
        Toggle("Automatic switching", isOn: $switcher.isAutomaticSwitchingEnabled)
        Button("Check Now") {
            switcher.scheduleCheck(reason: "Check now clicked")
        }

        Divider()

        Button("About YubiGPG Toggle") {
            openWindow(id: YubiGPGToggleApp.aboutWindowID)
            NSApplication.shared.activate()
        }
        Button("Settings…") {
            openWindow(id: YubiGPGToggleApp.mainWindowID)
            // The app has no Dock icon (LSUIElement), so macOS will not bring
            // the window to the front on its own. Do it explicitly.
            NSApplication.shared.activate()
        }
        // ⌘, is the standard macOS shortcut for Settings/Preferences.
        .keyboardShortcut(",")

        Divider()

        Button("Quit YubiGPG Toggle") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
