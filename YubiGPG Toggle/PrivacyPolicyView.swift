//
//  PrivacyPolicyView.swift
//  YubiGPG Toggle
//
//  The Privacy Policy window, opened from "Privacy Policy" in the menu bar menu.
//  The text is PRIVACY.md from the repository root, which the app bundles as a
//  resource through the YubiGPG Toggle/PRIVACY.md symlink.
//

import SwiftUI

struct PrivacyPolicyView: View {
    private let lines = AboutText.privacyPolicy()
        .components(separatedBy: .newlines)
        .filter { !$0.isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(lines, id: \.self) { line in
                    row(line)
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .frame(width: 520, height: 480)
    }

    /// `Text` styles bold, code and links, but not headings or lists, so those are done here.
    /// shortcut: knows only the Markdown that PRIVACY.md uses; a unit test fails if it uses more.
    @ViewBuilder
    private func row(_ line: String) -> some View {
        if line.hasPrefix("# ") {
            Text(line.dropFirst(2)).font(.title2.bold()).accessibilityAddTraits(.isHeader)
        } else if line.hasPrefix("## ") {
            Text(line.dropFirst(3)).font(.headline).padding(.top, 6).accessibilityAddTraits(.isHeader)
        } else if line.hasPrefix("- ") {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("•").accessibilityHidden(true)
                Text(LocalizedStringKey(String(line.dropFirst(2))))
            }
        } else {
            Text(LocalizedStringKey(line))
        }
    }
}

#Preview {
    PrivacyPolicyView()
}
