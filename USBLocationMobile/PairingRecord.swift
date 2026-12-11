import Foundation
import IDevice
import Security

enum PairingRecord {
    private static let maximumSize = 128 * 1024

    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Bundle.main.bundleIdentifier ?? "USBLocationMobile",
            kSecAttrAccount as String: "DeveloperPairing"
        ]
    }

    static func load() throws -> Data? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try check(status)
        guard let data = result as? Data else { throw MobileLocationError.invalidPairing }
        return data
    }

    static func importFile(_ url: URL) throws {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let data = try file.read(upToCount: maximumSize + 1) ?? Data()
        guard !data.isEmpty, data.count <= maximumSize else {
            throw MobileLocationError.invalidPairing
        }

        let record = try parse(data)
        rp_pairing_file_free(record)

        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            try check(SecItemAdd(item as CFDictionary, nil))
        } else {
            try check(status)
        }
    }

    static func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    static func parse(_ data: Data) throws -> OpaquePointer {
        var record: OpaquePointer?
        let error = data.withUnsafeBytes { bytes in
            rp_pairing_file_from_bytes(bytes.bindMemory(to: UInt8.self).baseAddress, UInt(bytes.count), &record)
        }
        if let error {
            idevice_error_free(error)
            if let record { rp_pairing_file_free(record) }
            throw MobileLocationError.invalidPairing
        }
        guard let record else { throw MobileLocationError.invalidPairing }
        return record
    }

    private static func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else {
            throw MobileLocationError.pairingStorage(status)
        }
    }
}
