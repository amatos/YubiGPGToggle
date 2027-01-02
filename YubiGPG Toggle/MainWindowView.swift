//
//  MainWindowView.swift
//  YubiGPG Toggle
//
//  The contents of the main "YubiGPG Toggle" window (opened from the menu bar
//  icon > "Settings…"). It only displays state from KeySwitcher and
//  forwards your clicks to it; no logic lives here.
//

import SwiftUI

struct MainWindowView: View {
    @Bindable var switcher: KeySwitcher

    var body: some View {
        Form {
            statusSection
            keySelectionSection
            connectedKeysSection
            activitySection
            generalSection
        }
        .formStyle(.grouped)
        .frame(minWidth: 480, minHeight: 560)
        .toolbar {
            ToolbarItem {
                Button("Check now", systemImage: "arrow.clockwise") {
                    switcher.scheduleCheck(reason: "Check now clicked")
                }
                .help("Read all YubiKeys again (after a 3 second settle delay)")
            }
        }
    }

    // MARK: - Sections

    private var statusSection: some View {
        Section("Status") {
            HStack {
                Image(systemName: switcher.menuBarSymbolName)
                    .font(.title2)
                VStack(alignment: .leading) {
                    Text(KeySwitcher.describe(switcher.keyInUse)).font(.headline)
                    Text(statusDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if switcher.isChecking {
                    ProgressView().controlSize(.small)
                }
            }
            Toggle("Automatic switching", isOn: $switcher.isAutomaticSwitchingEnabled)
            if let lastCheck = switcher.lastCheck {
                LabeledContent("Last check", value: lastCheck.formatted(date: .omitted, time: .standard))
            }
        }
    }

    private var keySelectionSection: some View {
        Section {
            Picker(selection: $switcher.primaryKeySerial) {
                serialOptions
            } label: {
                Text("Preferred key")
                Text("Used when plugged in")
            }
            Picker(selection: $switcher.laptopKeySerial) {
                serialOptions
            } label: {
                Text("Fallback key")
                Text("Used the rest of the time")
            }
            if let primary = switcher.primaryKeySerial, primary == switcher.laptopKeySerial {
                Text("The preferred key and fallback key must be different keys.")
                    .foregroundStyle(.red)
            }
        } header: {
            Text("Keys")
        } footer: {
            Text("Serial numbers are the ones `ykman list` prints.")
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
        Section {
            if switcher.connectedKeys.isEmpty {
                Text("None found").foregroundStyle(.secondary)
            }
            if switcher.connectedKeys.count > 2 {
                Label(
                    "\(switcher.connectedKeys.count) YubiKeys are plugged in. Only the preferred and fallback keys are switched automatically; the others are left as they are.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .foregroundStyle(.orange)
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
        } header: {
            if switcher.connectedKeys.isEmpty {
                Text("Plugged-in YubiKeys")
            } else {
                Text("Plugged-in YubiKeys (\(switcher.connectedKeys.count))")
            }
        } footer: {
            if switcher.isAutomaticSwitchingEnabled {
                Text("Pause automatic switching to turn keys on or off by hand.")
            }
        }
    }

    private var activitySection: some View {
        Section("Recent activity") {
            if switcher.activity.isEmpty {
                Text("Nothing yet").foregroundStyle(.secondary)
            }
            ForEach(switcher.activity) { entry in
                Text("\(entry.date.formatted(date: .omitted, time: .standard))  \(entry.message)")
                    .font(.caption.monospaced())
                    .foregroundStyle(entry.isError ? .red : .primary)
                    .textSelection(.enabled)
            }
        }
    }

    private var generalSection: some View {
        Section("General") {
            Toggle("Launch at login", isOn: Binding(
                get: { switcher.isLaunchAtLoginEnabled },
                set: { switcher.setLaunchAtLogin($0) }
            ))
        }
    }

    // MARK: - Text helpers

    private var statusDetail: String {
        if !switcher.isAutomaticSwitchingEnabled {
            return "Paused: the app is watching but will not change anything."
        }
        switch switcher.keyInUse {
        case .primary:
            return "Preferred key is plugged in: preferred key OpenPGP on, fallback key OpenPGP off."
        case .laptop:
            return switcher.location == .atDesk
                ? "Preferred key is plugged in, but its OpenPGP is off."
                : "Preferred key is not plugged in: fallback key OpenPGP on."
        case let .other(serial):
            return "\(serial) has OpenPGP on. It isn't your preferred or fallback key."
        case let .several(serials):
            let names = serials.map { serial in
                if serial == switcher.primaryKeySerial { return "\(serial) (preferred)" }
                if serial == switcher.laptopKeySerial { return "\(serial) (fallback)" }
                return "\(serial)"
            }
            return "gpg could use any of them: \(names.joined(separator: ", "))."
        case .noKey:
            return "No plugged-in YubiKey has OpenPGP on."
        case .notConfigured:
            return "Pick a preferred key and a fallback key below."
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
        if serial == switcher.primaryKeySerial { return "· preferred" }
        if serial == switcher.laptopKeySerial { return "· fallback" }
        return ""
    }
}

#Preview {
    // startMonitoring: false so the preview never touches real YubiKeys.
    MainWindowView(switcher: KeySwitcher(startMonitoring: false))
}
