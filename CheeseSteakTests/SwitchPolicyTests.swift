//
//  SwitchPolicyTests.swift
//  CheeseSteakTests
//
//  One test per real-world situation. If you change a rule in
//  SwitchPolicy.swift, the matching test here should change too.
//

import Testing

struct SwitchPolicyTests {

    let desk: UInt32 = 13_125_942
    let laptop: UInt32 = 32_146_072

    private func key(_ serial: UInt32, openPGP: Bool) -> ObservedKey {
        ObservedKey(serial: serial, isOpenPGPEnabled: openPGP)
    }

    private func plan(_ connected: [ObservedKey]) -> [PlannedAction] {
        SwitchPolicy.plan(deskKeySerial: desk, laptopKeySerial: laptop, connected: connected)
    }

    // MARK: At the desk

    @Test func dockingDisablesLaptopKey() {
        #expect(plan([key(desk, openPGP: true), key(laptop, openPGP: true)])
                == [.setOpenPGP(serial: laptop, enabled: false)])
    }

    @Test func atDeskAndAlreadyCorrectDoesNothing() {
        #expect(plan([key(desk, openPGP: true), key(laptop, openPGP: false)]).isEmpty)
    }

    @Test func atDeskEnablesDeskKeyFirstThenDisablesLaptopKey() {
        #expect(plan([key(desk, openPGP: false), key(laptop, openPGP: true)])
                == [.setOpenPGP(serial: desk, enabled: true), .setOpenPGP(serial: laptop, enabled: false)])
    }

    @Test func atDeskWithoutLaptopKeyOnlyFixesDeskKey() {
        #expect(plan([key(desk, openPGP: false)]) == [.setOpenPGP(serial: desk, enabled: true)])
        #expect(plan([key(desk, openPGP: true)]).isEmpty)
    }

    // MARK: Away

    @Test func undockingEnablesLaptopKey() {
        #expect(plan([key(laptop, openPGP: false)]) == [.setOpenPGP(serial: laptop, enabled: true)])
    }

    @Test func awayAndAlreadyCorrectDoesNothing() {
        #expect(plan([key(laptop, openPGP: true)]).isEmpty)
    }

    @Test func noKeysPluggedInDoesNothing() {
        #expect(plan([]).isEmpty)
    }

    @Test func unrelatedKeysAreIgnored() {
        let stranger: UInt32 = 99_999_999
        #expect(plan([key(stranger, openPGP: false), key(laptop, openPGP: true)]).isEmpty)
        #expect(SwitchPolicy.location(deskKeySerial: desk, laptopKeySerial: laptop,
                                      connected: [key(stranger, openPGP: true)]) == .away)
    }

    // MARK: Not configured

    @Test func doesNothingUntilBothKeysArePicked() {
        let everything = [key(desk, openPGP: false), key(laptop, openPGP: true)]
        #expect(SwitchPolicy.plan(deskKeySerial: nil, laptopKeySerial: laptop, connected: everything).isEmpty)
        #expect(SwitchPolicy.plan(deskKeySerial: desk, laptopKeySerial: nil, connected: everything).isEmpty)
        #expect(SwitchPolicy.location(deskKeySerial: nil, laptopKeySerial: nil, connected: everything) == .notConfigured)
    }

    @Test func doesNothingWhenSameKeyPickedTwice() {
        let connected = [key(laptop, openPGP: true)]
        #expect(SwitchPolicy.plan(deskKeySerial: laptop, laptopKeySerial: laptop, connected: connected).isEmpty)
        #expect(SwitchPolicy.location(deskKeySerial: laptop, laptopKeySerial: laptop, connected: connected) == .notConfigured)
    }

    // MARK: Location

    @Test func locationFollowsDeskKey() {
        #expect(SwitchPolicy.location(deskKeySerial: desk, laptopKeySerial: laptop,
                                      connected: [key(desk, openPGP: true)]) == .atDesk)
        #expect(SwitchPolicy.location(deskKeySerial: desk, laptopKeySerial: laptop,
                                      connected: [key(laptop, openPGP: true)]) == .away)
    }
}
