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

    @Test func purposeIsNotEmpty() {
        #expect(!AboutText.purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}
