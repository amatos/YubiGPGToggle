//
//  SwitchPolicyTests.swift
//  YubiGPGToggleTests
//
//  One test per real-world situation. If you change a rule in
//  SwitchPolicy.swift, the matching test here should change too.
//

import Testing

struct SwitchPolicyTests {

    let primary: UInt32 = 13_125_942
    let laptop: UInt32 = 32_146_072

    private func key(_ serial: UInt32, openPGP: Bool) -> ObservedKey {
        ObservedKey(serial: serial, isOpenPGPEnabled: openPGP)
    }

    private func plan(_ connected: [ObservedKey]) -> [PlannedAction] {
        SwitchPolicy.plan(primaryKeySerial: primary, laptopKeySerial: laptop, connected: connected)
    }

    // MARK: At the desk

    @Test func dockingDisablesLaptopKey() {
        #expect(plan([key(primary, openPGP: true), key(laptop, openPGP: true)])
                == [.setOpenPGP(serial: laptop, enabled: false)])
    }

    @Test func atDeskAndAlreadyCorrectDoesNothing() {
        #expect(plan([key(primary, openPGP: true), key(laptop, openPGP: false)]).isEmpty)
    }

    @Test func atDeskEnablesPrimaryKeyFirstThenDisablesLaptopKey() {
        #expect(plan([key(primary, openPGP: false), key(laptop, openPGP: true)])
                == [.setOpenPGP(serial: primary, enabled: true), .setOpenPGP(serial: laptop, enabled: false)])
    }

    @Test func atDeskWithoutLaptopKeyOnlyFixesPrimaryKey() {
        #expect(plan([key(primary, openPGP: false)]) == [.setOpenPGP(serial: primary, enabled: true)])
        #expect(plan([key(primary, openPGP: true)]).isEmpty)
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
        #expect(SwitchPolicy.location(primaryKeySerial: primary, laptopKeySerial: laptop,
                                      connected: [key(stranger, openPGP: true)]) == .away)
    }

    // MARK: Unreadable keys

    private func canDecide(_ connected: [ObservedKey], unreadable: Bool) -> Bool {
        SwitchPolicy.canDecide(primaryKeySerial: primary, laptopKeySerial: laptop,
                               connected: connected, hasUnreadableYubiKey: unreadable)
    }

    @Test func unreadableKeyBlocksSwitchingWhenItCouldBeThePrimaryKey() {
        #expect(!canDecide([key(laptop, openPGP: false)], unreadable: true))
        #expect(!canDecide([], unreadable: true))
    }

    @Test func keyWithoutSerialNumberCannotBeThePrimaryKey() {
        #expect(!SwitchPolicy.couldBePrimaryKey(afterReadError: ManagementProtocolError.noSerialNumber))
    }

    @Test func keyThatFailsForAnotherReasonCouldBeThePrimaryKey() {
        #expect(SwitchPolicy.couldBePrimaryKey(afterReadError: ManagementProtocolError.responseTooShort))
        #expect(SwitchPolicy.couldBePrimaryKey(afterReadError: OpenPGPProtocolError.unreadableSerial))
    }

    @Test func unreadableKeyDoesNotMatterWhenPrimaryKeyWasRead() {
        #expect(canDecide([key(primary, openPGP: true)], unreadable: true))
    }

    @Test func absentPrimaryKeyMeansAwayWhenEveryKeyWasRead() {
        #expect(canDecide([key(laptop, openPGP: false)], unreadable: false))
    }

    // MARK: Not configured

    @Test func doesNothingUntilBothKeysArePicked() {
        let everything = [key(primary, openPGP: false), key(laptop, openPGP: true)]
        #expect(SwitchPolicy.plan(primaryKeySerial: nil, laptopKeySerial: laptop, connected: everything).isEmpty)
        #expect(SwitchPolicy.plan(primaryKeySerial: primary, laptopKeySerial: nil, connected: everything).isEmpty)
        #expect(SwitchPolicy.location(primaryKeySerial: nil, laptopKeySerial: nil, connected: everything) == .notConfigured)
    }

    @Test func doesNothingWhenSameKeyPickedTwice() {
        let connected = [key(laptop, openPGP: true)]
        #expect(SwitchPolicy.plan(primaryKeySerial: laptop, laptopKeySerial: laptop, connected: connected).isEmpty)
        #expect(SwitchPolicy.location(primaryKeySerial: laptop, laptopKeySerial: laptop, connected: connected) == .notConfigured)
    }

    // MARK: Location

    @Test func locationFollowsPrimaryKey() {
        #expect(SwitchPolicy.location(primaryKeySerial: primary, laptopKeySerial: laptop,
                                      connected: [key(primary, openPGP: true)]) == .atDesk)
        #expect(SwitchPolicy.location(primaryKeySerial: primary, laptopKeySerial: laptop,
                                      connected: [key(laptop, openPGP: true)]) == .away)
    }

    // MARK: Key in use

    private func keyInUse(_ connected: [ObservedKey], unreadable: Bool = false) -> KeyInUse {
        SwitchPolicy.keyInUse(primaryKeySerial: primary, laptopKeySerial: laptop,
                              connected: connected, hasUnreadableYubiKey: unreadable)
    }

    @Test func keyInUseIsTheOneWithOpenPGPOn() {
        #expect(keyInUse([key(primary, openPGP: true), key(laptop, openPGP: false)]) == .primary)
        #expect(keyInUse([key(laptop, openPGP: true)]) == .laptop)
        #expect(keyInUse([key(primary, openPGP: false), key(laptop, openPGP: true)]) == .laptop)
        #expect(keyInUse([key(laptop, openPGP: false), key(999, openPGP: true)]) == .other(serial: 999))
    }

    @Test func everyActiveKeyIsReportedWhenThereAreSeveral() {
        #expect(keyInUse([key(primary, openPGP: true), key(laptop, openPGP: true)])
                == .several(serials: [primary, laptop]))
        #expect(keyInUse([key(primary, openPGP: true), key(laptop, openPGP: false), key(999, openPGP: true)])
                == .several(serials: [primary, 999]))
    }

    @Test func noKeyInUseWhenUnpluggedOrTurnedOff() {
        #expect(keyInUse([]) == .noKey)
        #expect(keyInUse([key(primary, openPGP: false), key(laptop, openPGP: false)]) == .noKey)
    }

    @Test func noKeyInUseIsReportedUntilBothKeysArePicked() {
        #expect(SwitchPolicy.keyInUse(primaryKeySerial: nil, laptopKeySerial: laptop,
                                      connected: [key(laptop, openPGP: true)], hasUnreadableYubiKey: false) == .notConfigured)
    }

    @Test func keyInUseIsUnknownWhenTheUnreadableKeyCouldBeThePrimaryKey() {
        #expect(keyInUse([key(laptop, openPGP: false)], unreadable: true) == .unknown)
        #expect(keyInUse([key(laptop, openPGP: true)], unreadable: true) == .unknown)
        #expect(keyInUse([key(primary, openPGP: true)], unreadable: true) == .primary)
    }
}
