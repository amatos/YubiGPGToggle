//
//  ThirdPartySoftwareView.swift
//  YubiGPG Toggle
//
//  The Third-Party Software window, opened from the button in the About window.
//  The text lives in YubiGPGToggleCore/AboutText.swift.
//

import SwiftUI

struct ThirdPartySoftwareView: View {
    private let sparkleLicense = AboutText.sparkleLicense()

    var body: some View {
        VStack(spacing: 12) {
            Text(LocalizedStringKey(AboutText.thirdPartySoftware))
                .frame(width: LicenseBox.textWidth, alignment: .leading)
            LicenseBox(text: sparkleLicense, height: 300)
        }
        .padding(20)
    }
}

#Preview {
    ThirdPartySoftwareView()
}
