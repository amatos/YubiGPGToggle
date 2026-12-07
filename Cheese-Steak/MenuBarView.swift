//
//  MenuBarView.swift
//  Cheese-Steak
//
//  The panel that drops down from the menu bar icon. It only displays state
//  from KeySwitcher and forwards your clicks to it; no logic lives here.
//

import SwiftUI

struct MenuBarView: View {
    @Bindable var switcher: KeySwitcher

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            statusSection
            Divider()
            keySelectionSection
            Divider()
            connectedKeysSection
            Divider()
            activitySection
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 360)
    }

    // MARK: - Sections

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: switcher.menuBarSymbolName)
                Text(KeySwitcher.describe(switcher.location)).font(.headline)
                Spacer()
                if switcher.isChecking {
                    ProgressView().controlSize(.small)
                }
            }
            Text(statusDetail)
                .font(.caption)
                .foregroundStyle(.secondary)
            Toggle("Automatic switching", isOn: $switcher.isAutomaticSwitchingEnabled)
        }
    }

    private var keySelectionSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Desk key (on the dock)", selection: $switcher.deskKeySerial) {
                serialOptions
            }
            Picker("Laptop key (in the Mac)", selection: $switcher.laptopKeySerial) {
                serialOptions
            }
            if let desk = switcher.deskKeySerial, desk == switcher.laptopKeySerial {
                Text("The desk key and laptop key must be different keys.")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    /// "Not set" plus every serial we have ever seen, with its model if known.
    @ViewBuilder
    private var serialOptions: some View {
        Text("Not set").tag(UInt32?.none)
        ForEach(switcher.knownSerials, id: \.self) { serial in
            let pluggedIn = switcher.connectedKeys.contains { $0.serial == serial }
            let model = switcher.knownDeviceInfo[serial].map { " · \($0.modelName)" } ?? ""
            Text("\(String(serial))\(model)\(pluggedIn ? "" : " (unplugged)")").tag(UInt32?.some(serial))
        }
    }

    private var connectedKeysSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Plugged-in YubiKeys").font(.subheadline.bold())
            if switcher.connectedKeys.isEmpty {
                Text("None found").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(switcher.connectedKeys) { key in
                HStack {
                    VStack(alignment: .leading) {
                        Text("\(String(key.serial)) \(role(of: key.serial))")
                        Text(details(of: key))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .help(key.slotName)
                        Text("OpenPGP \(key.isOpenPGPEnabled ? "ON" : "OFF")")
                            .font(.caption)
                            .foregroundStyle(key.isOpenPGPEnabled ? .green : .secondary)
                    }
                    Spacer()
                    // Manual override, only while automatic switching is paused.
                    Button(key.isOpenPGPEnabled ? "Turn off" : "Turn on") {
                        switcher.manuallySetOpenPGP(serial: key.serial, enabled: !key.isOpenPGPEnabled)
                    }
                    .disabled(switcher.isAutomaticSwitchingEnabled || switcher.isChecking)
                    .help(switcher.isAutomaticSwitchingEnabled
                          ? "Pause automatic switching to change keys by hand"
                          : "Toggle the OpenPGP applet on this key")
                }
            }
        }
    }

    private var activitySection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Recent activity").font(.subheadline.bold())
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(switcher.activity) { entry in
                        Text("\(entry.date.formatted(date: .omitted, time: .standard))  \(entry.message)")
                            .font(.caption.monospaced())
                            .foregroundStyle(entry.isError ? .red : .primary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(height: 120)
        }
    }

    private var footer: some View {
        HStack {
            Toggle("Launch at login", isOn: Binding(
                get: { switcher.isLaunchAtLoginEnabled },
                set: { switcher.setLaunchAtLogin($0) }
            ))
            Spacer()
            Button("Check now") {
                switcher.scheduleCheck(reason: "Check now clicked")
            }
            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
        }
    }

    // MARK: - Text helpers

    private var statusDetail: String {
        if !switcher.isAutomaticSwitchingEnabled {
            return "Paused: the app is watching but will not change anything."
        }
        switch switcher.location {
        case .atDesk:
            return "Desk key is plugged in: desk key OpenPGP on, laptop key OpenPGP off."
        case .away:
            return "Desk key is not plugged in: laptop key OpenPGP on."
        case .notConfigured:
            return "Pick a desk key and a laptop key below."
        }
    }

    /// e.g. "YubiKey 5C Nano · fw 5.7.1 · In the Mac".
    private func details(of key: ConnectedYubiKey) -> String {
        var parts: [String] = []
        if let info = key.deviceInfo {
            parts.append(info.modelName)
            parts.append("fw \(info.firmwareVersion)")
        } else {
            // The model can only be read while OpenPGP is off; see KeySwitcher.knownDeviceInfo.
            parts.append("YubiKey")
            if let firmware = key.firmwareVersion { parts.append("fw \(firmware)") }
        }
        parts.append(key.connection?.description ?? "Port unknown")
        return parts.joined(separator: " · ")
    }

    private func role(of serial: UInt32) -> String {
        if serial == switcher.deskKeySerial { return "· desk" }
        if serial == switcher.laptopKeySerial { return "· laptop" }
        return ""
    }
}

#Preview {
    // startMonitoring: false so the preview never touches real YubiKeys.
    MenuBarView(switcher: KeySwitcher(startMonitoring: false))
}
