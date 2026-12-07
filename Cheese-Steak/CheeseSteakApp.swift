//
//  CheeseSteakApp.swift
//  Cheese-Steak
//
//  App entry point. Cheese Steak is a menu bar app (no Dock icon, no main
//  window): `LSUIElement` is set to YES in the target's build settings.
//
//  What it does: keeps exactly one YubiKey's OpenPGP applet active.
//    - At the desk (desk key plugged in): desk key ON, laptop key OFF.
//    - Away (desk key not plugged in):    laptop key ON.
//  See SwitchPolicy.swift for the exact rules and KeySwitcher.swift for how
//  and when they are applied.
//

import SwiftUI

@main
struct CheeseSteakApp: App {
    /// Created once when the app launches. Creating it starts monitoring
    /// immediately, even before you open the menu.
    @State private var switcher = KeySwitcher()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(switcher: switcher)
        } label: {
            Image(systemName: switcher.menuBarSymbolName)
        }
        // .window gives us a small panel (pickers, toggles) instead of a plain menu.
        .menuBarExtraStyle(.window)
    }
}
