//
//  AboutView.swift
//  YubiGPG Toggle
//
//  The About window, opened from "About YubiGPG Toggle" in the menu bar menu.
//  Shows the app icon, name, version and git commit, what the app is for, the
//  copyright line, the license, third-party software and trademarks. The text
//  lives in YubiGPGToggleCore/AboutText.swift.
//

import SwiftUI

struct AboutView: View {
    private static func infoValue(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "?"
    }

    private let name = infoValue("CFBundleDisplayName")
    private let versionLine = AboutText.versionLine(
        version: infoValue("CFBundleShortVersionString"),
        build: infoValue("CFBundleVersion"),
        commit: infoValue("GitCommit")
    )
    private let license = AboutText.license()
    private let sparkleLicense = AboutText.sparkleLicense()

    /// The app icon, loaded from the bundle's AppIcon resource (built from the
    /// AppIcon asset set). `NSApplication.applicationIconImage` returns the
    /// generic placeholder for this menu bar (LSUIElement) app, so it is only
    /// the fallback.
    private let icon: NSImage = Bundle.main.image(forResource: "AppIcon")
        ?? NSApplication.shared.applicationIconImage
        ?? NSImage()

    /// Font size of the license text: the system caption size.
    private static let licenseFontSize = NSFont.preferredFont(forTextStyle: .caption1).pointSize

    /// Width of `AboutText.licenseColumns` characters of the license font, so the
    /// license keeps its own line breaks instead of being re-wrapped.
    private static let licenseTextWidth: CGFloat = {
        let font = NSFont.monospacedSystemFont(ofSize: licenseFontSize, weight: .regular)
        let line = String(repeating: "0", count: AboutText.licenseColumns)
        return ceil(line.size(withAttributes: [.font: font]).width)
    }()

    /// Width of the license box: the text, its 4 pt padding on each side, and
    /// room for a scroll bar.
    private static let licenseBoxWidth = licenseTextWidth + 8 + 16

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 64, height: 64)

            Text(name)
                .font(.title2.bold())

            Text(versionLine)
                .font(.caption)
                .textSelection(.enabled)
                .foregroundStyle(.secondary)

            Text(AboutText.purpose)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: Self.licenseBoxWidth)

            GroupBox("License") {
                licenseBox(license, height: 100)
            }

            GroupBox("Third-Party Software") {
                Text(LocalizedStringKey(AboutText.thirdPartySoftware))
                    .frame(width: Self.licenseTextWidth, alignment: .leading)
                licenseBox(sparkleLicense, height: 60)
            }

            GroupBox("Trademarks") {
                Text(AboutText.trademarks)
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: Self.licenseTextWidth, alignment: .leading)
                    .padding(4)
                    .frame(width: Self.licenseBoxWidth)
            }

            Text(AboutText.copyright)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        // The window is as wide as the license box plus this padding.
        .padding(20)
    }

    private func licenseBox(_ text: String, height: CGFloat) -> some View {
        ScrollView {
            Text(text)
                .font(.system(size: Self.licenseFontSize, design: .monospaced))
                .textSelection(.enabled)
                .frame(width: Self.licenseTextWidth, alignment: .leading)
                .padding(4)
        }
        .frame(width: Self.licenseBoxWidth, height: height)
    }
}

#Preview {
    AboutView()
}
