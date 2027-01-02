//
//  AboutText.swift
//  YubiGPG Toggle
//
//  The text shown in the About window (AboutView.swift): what the app is for,
//  the version line, the copyright line, the license and trademarks. Also the
//  text of the Privacy Policy and Third-Party Software windows.
//
//  The license is not copied here: it is read at run time from the LICENSE
//  file at the repository root, which the app bundles as a resource through
//  the YubiGPG Toggle/LICENSE symlink.
//
//  This file is shared between the app and the unit tests (see the
//  YubiGPGToggleCore folder).
//

import Foundation

enum AboutText {
    static let purpose = """
        Keeps exactly one YubiKey's OpenPGP applet active. Your fallback key is \
        always there. When your preferred key is plugged in, it takes over, and the \
        fallback key's OpenPGP turns off. Both keys hold the same subkeys, so gpg \
        works either way. Any other YubiKey is left as it is.
        """

    /// The About window is sized to show this many characters per license line,
    /// so the license is never re-wrapped. Every line of LICENSE must fit.
    static let licenseColumns = 80

    static let copyright = "Copyright © 2026 Alberth Matos. Released under the MIT License."

    /// The version line. `commit` is empty in builds started from Xcode, which
    /// do not go through the Makefile, and is then left out.
    static func versionLine(version: String, build: String, commit: String) -> String {
        let line = "Version \(version) (\(build))"
        return commit.isEmpty ? line : "\(line) · \(commit)"
    }

    /// Markdown, so that Sparkle's name is a link.
    static let thirdPartySoftware = "YubiGPG Toggle uses [Sparkle](https://sparkle-project.org) to update itself. Sparkle's license:"

    static let trademarks = """
        YubiKey is a trademark of Yubico. Other product and company names mentioned in \
        YubiGPG Toggle may be trademarks of their respective owners. YubiGPG Toggle is \
        an independent app, with no affiliation with or endorsement from them.
        """

    /// The license text, read from the LICENSE resource in `bundle`.
    static func license(in bundle: Bundle = .main) -> String {
        text(ofResource: "LICENSE", in: bundle) ?? missingLicense
    }

    /// Sparkle's license text, read from the Sparkle-LICENSE resource in `bundle`.
    static func sparkleLicense(in bundle: Bundle = .main) -> String {
        text(ofResource: "Sparkle-LICENSE", in: bundle) ?? missingSparkleLicense
    }

    /// The privacy policy (Markdown), read from the PRIVACY.md resource in `bundle`.
    static func privacyPolicy(in bundle: Bundle = .main) -> String {
        text(ofResource: "PRIVACY.md", in: bundle) ?? missingPrivacyPolicy
    }

    private static func text(ofResource name: String, in bundle: Bundle) -> String? {
        guard let url = bundle.url(forResource: name, withExtension: nil),
              let text = try? String(contentsOf: url, encoding: .utf8)
        else {
            return nil
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Shown in place of the license if the LICENSE resource is missing.
    static let missingLicense = "The license file is missing from this copy of the app. YubiGPG Toggle is released under the MIT License."

    /// Shown in place of the privacy policy if the PRIVACY.md resource is missing.
    static let missingPrivacyPolicy = "The privacy policy is missing from this copy of the app. Read it at <https://github.com/amatos/YubiGPGToggle/blob/main/PRIVACY.md>."

    /// Shown in place of Sparkle's license if the Sparkle-LICENSE resource is missing.
    static let missingSparkleLicense = "Sparkle's license file is missing from this copy of the app. Read it at https://github.com/sparkle-project/Sparkle/blob/2.x/LICENSE."
}
