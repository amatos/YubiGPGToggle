//
//  AboutTextTests.swift
//  YubiGPGToggleTests
//

import Foundation
import Testing

struct AboutTextTests {

    /// The LICENSE file at the repository root, found relative to this source file.
    private static let licenseURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("LICENSE")

    private func licenseFile() throws -> String {
        try String(contentsOf: Self.licenseURL, encoding: .utf8)
    }

    /// A bundle in a new temporary directory, holding a copy of LICENSE if asked.
    private func makeBundle(withLicense: Bool) throws -> Bundle {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("AboutTextTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if withLicense {
            try FileManager.default.copyItem(at: Self.licenseURL, to: dir.appendingPathComponent("LICENSE"))
        }
        return try #require(Bundle(url: dir))
    }

    @Test func licenseIsReadFromTheBundledLicenseFile() throws {
        let bundle = try makeBundle(withLicense: true)
        let file = try licenseFile().trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(AboutText.license(in: bundle) == file)
    }

    @Test func missingLicenseFileFallsBackToNotice() throws {
        let bundle = try makeBundle(withLicense: false)
        #expect(AboutText.license(in: bundle) == AboutText.missingLicense)
        #expect(AboutText.missingLicense.contains("MIT License"))
    }

    @Test func appBundlesTheRepositoryLicense() throws {
        let link = Self.licenseURL
            .deletingLastPathComponent()
            .appendingPathComponent("YubiGPG Toggle/LICENSE")
        let destination = try FileManager.default.destinationOfSymbolicLink(atPath: link.path)
        #expect(destination == "../LICENSE")
    }

    @Test func licenseIsMIT() throws {
        #expect(try licenseFile().hasPrefix("MIT License"))
        #expect(AboutText.copyright.contains("MIT License"))
    }

    @Test func copyrightNamesTheSameHolderAndYearAsTheLicense() throws {
        #expect(try licenseFile().contains("Copyright (c) 2026 Alberth Matos"))
        #expect(AboutText.copyright.contains("2026 Alberth Matos"))
    }

    @Test func trademarksMatchTheWebsite() throws {
        let page = Self.licenseURL.deletingLastPathComponent().appendingPathComponent("site/index.html")
        let words = try String(contentsOf: page, encoding: .utf8).split(whereSeparator: \.isWhitespace)
        #expect(words.joined(separator: " ").contains(AboutText.trademarks))
    }

    @Test func everyLicenseLineFitsTheAboutWindowColumns() throws {
        for line in try licenseFile().split(separator: "\n", omittingEmptySubsequences: false) {
            #expect(line.count <= AboutText.licenseColumns, "Too long: \(line)")
        }
    }

    @Test func versionLineShowsTheCommit() {
        #expect(AboutText.versionLine(version: "0.3", build: "46", commit: "cbe5706") == "Version 0.3 (46) · cbe5706")
    }

    @Test func versionLineLeavesOutAMissingCommit() {
        #expect(AboutText.versionLine(version: "0.3", build: "12", commit: "") == "Version 0.3 (12)")
    }

    @Test func sparkleLicenseIsReadFromTheBundledFile() throws {
        let appFolder = Self.licenseURL.deletingLastPathComponent().appendingPathComponent("YubiGPG Toggle")
        let bundle = try #require(Bundle(url: appFolder))
        let text = AboutText.sparkleLicense(in: bundle)
        #expect(text.hasPrefix("Copyright (c) 2006-2013 Andy Matuschak."))
        #expect(text.contains("EXTERNAL LICENSES"))
    }

    @Test func missingSparkleLicenseFallsBackToNotice() throws {
        let bundle = try makeBundle(withLicense: true)
        #expect(AboutText.sparkleLicense(in: bundle) == AboutText.missingSparkleLicense)
    }

    @Test func privacyPolicyIsReadFromTheBundledFile() throws {
        let root = Self.licenseURL.deletingLastPathComponent()
        let bundle = try #require(Bundle(url: root.appendingPathComponent("YubiGPG Toggle")))
        let file = try String(contentsOf: root.appendingPathComponent("PRIVACY.md"), encoding: .utf8)
        #expect(AboutText.privacyPolicy(in: bundle) == file.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    @Test func missingPrivacyPolicyFallsBackToNotice() throws {
        let bundle = try makeBundle(withLicense: true)
        #expect(AboutText.privacyPolicy(in: bundle) == AboutText.missingPrivacyPolicy)
    }

    /// PrivacyPolicyView shows only headings, "- " lists and one-line paragraphs, and needs unique lines.
    @Test func privacyPolicyUsesOnlyMarkdownTheWindowCanShow() throws {
        let file = Self.licenseURL.deletingLastPathComponent().appendingPathComponent("PRIVACY.md")
        let blocks = try String(contentsOf: file, encoding: .utf8).components(separatedBy: .newlines).filter { !$0.isEmpty }
        for line in blocks {
            #expect(line.wholeMatch(of: /(#{1,2} |- |\*\*|[A-Za-z]).*/) != nil, "Not supported: \(line)")
        }
        #expect(Set(blocks).count == blocks.count)
    }

    @Test func purposeIsNotEmpty() {
        #expect(!AboutText.purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}
