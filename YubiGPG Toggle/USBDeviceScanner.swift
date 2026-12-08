//
//  USBDeviceScanner.swift
//  YubiGPG Toggle
//
//  Lists the YubiKeys in the Mac's USB device tree, and for each one whether
//  it is plugged straight into the Mac or through a hub/dock.
//
//  This only reads the I/O Registry (the same tree `ioreg -p IOUSB` prints);
//  it never opens or talks to a device, so it needs no extra entitlement.
//  USBConnection.swift matches these entries up with the smart card readers.
//
//  To see the same thing by hand:
//      ioreg -p IOUSB -w0
//

import Foundation
import IOKit

nonisolated enum USBDeviceScanner {

    /// Yubico's USB vendor ID.
    static let yubicoVendorID = 0x1050

    /// Every YubiKey currently in the USB device tree. Empty if the registry
    /// cannot be read; callers then simply show no location.
    static func yubiKeys() -> [USBYubiKeyDevice] {
        // Plain keys like idVendor are ignored in a matching dictionary, so
        // list every USB device and filter by vendor below.
        let matching = IOServiceMatching("IOUSBHostDevice")

        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var devices: [USBYubiKeyDevice] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard intProperty(service, "idVendor") == yubicoVendorID,
                  let productName = stringProperty(service, "USB Product Name") ?? stringProperty(service, "kUSBProductString"),
                  let bcdDevice = intProperty(service, "bcdDevice") else {
                continue
            }
            devices.append(USBYubiKeyDevice(
                productName: productName,
                bcdDevice: UInt16(truncatingIfNeeded: bcdDevice),
                connection: connection(of: service)
            ))
        }
        return devices
    }

    /// Looks one step up the USB tree. If the key's parent is another USB
    /// device, that is a hub (a dock is a hub too). Otherwise the parent is
    /// the USB controller, i.e. the key is plugged straight into a port.
    private static func connection(of service: io_service_t) -> USBConnection {
        var parent: io_registry_entry_t = 0
        guard IORegistryEntryGetParentEntry(service, kIOUSBPlaneName, &parent) == KERN_SUCCESS else {
            return .usbPort
        }
        defer { IOObjectRelease(parent) }
        if IOObjectConformsTo(parent, "IOUSBHostDevice") != 0 {
            return .hub
        }
        let controllerClass = IOObjectCopyClass(parent)?.takeRetainedValue() as String? ?? ""
        return USBConnectionMatcher.isBuiltInController(className: controllerClass) ? .macPort : .usbPort
    }

    /// The USB plane, as `ioreg -p IOUSB` uses it.
    private static let kIOUSBPlaneName = "IOUSB"

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    private static func stringProperty(_ entry: io_registry_entry_t, _ key: String) -> String? {
        property(entry, key) as? String
    }

    private static func intProperty(_ entry: io_registry_entry_t, _ key: String) -> Int? {
        (property(entry, key) as? NSNumber)?.intValue
    }
}
