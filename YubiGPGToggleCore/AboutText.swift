//
//  AboutText.swift
//  YubiGPG Toggle
//
//  The text shown in the About window (AboutView.swift): what the app is for,
//  the version line, the copyright line, and the license.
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
        Keeps exactly one YubiKey's OpenPGP applet active. At the desk, the primary \
        key's OpenPGP is on and the laptop key's is off. Away from the desk, the \
        laptop key's OpenPGP is on. Both keys hold the same subkeys, so gpg works \
        either way.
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

    /// The license text, read from the LICENSE resource in `bundle`.
    static func license(in bundle: Bundle = .main) -> String {
        guard let url = bundle.url(forResource: "LICENSE", withExtension: nil),
              let text = try? String(contentsOf: url, encoding: .utf8)
        else {
            return missingLicense
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Shown in place of the license if the LICENSE resource is missing.
    static let missingLicense = "The license file is missing from this copy of the app. YubiGPG Toggle is released under the MIT License."
}
