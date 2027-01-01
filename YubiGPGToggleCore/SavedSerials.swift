//
//  SavedSerials.swift
//  YubiGPG Toggle
//
//  Reads saved serial numbers. Anyone can change saved settings with
//  `defaults write`, so values that cannot be a serial are ignored.
//

import Foundation

extension UserDefaults {

    nonisolated func serial(forKey key: String) -> UInt32? {
        (object(forKey: key) as? Int).flatMap { UInt32(exactly: $0) }
    }

    nonisolated func serials(forKey key: String) -> [UInt32] {
        (array(forKey: key) as? [Int] ?? []).compactMap { UInt32(exactly: $0) }
    }
}
