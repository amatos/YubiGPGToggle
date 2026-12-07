//
//  AboutView.swift
//  Cheese-Steak
//
//  The About window, opened from "About Cheese Steak" in the menu bar menu.
//  Shows the app icon, name and version, what the app is for, the copyright
//  line and the license. The text lives in CheeseSteakCore/AboutText.swift.
//

import SwiftUI

struct AboutView: View {
    private static func infoValue(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "?"
    }

    private let name = infoValue("CFBundleDisplayName")
    private let version = infoValue("CFBundleShortVersionString")
    private let build = infoValue("CFBundleVersion")

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)

            Text(name)
                .font(.title2.bold())

            Text("Version \(version) (\(build))")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(AboutText.purpose)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            GroupBox("License") {
                ScrollView {
                    Text(AboutText.license)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(4)
                }
                .frame(height: 180)
            }

            Text(AboutText.copyright)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(20)
        .frame(width: 520)
    }
}

#Preview {
    AboutView()
}
