import Foundation
import Security

/// One non-synchronizable generic password in this app's default access group.
/// Use a distinct service per bundle and per *test*. Never log contents.
struct SessionVault {
  let service: String
  private var query: [String: Any] {
    [kSecClass as String: kSecClassGenericPassword,
     kSecAttrService as String: service,
     kSecAttrAccount as String: "diary-session-v1",
     kSecAttrSynchronizable as String: false]
  }
  enum Failure: Error { case os(OSStatus), invalidPayload }
  func write(_ value: String) throws {
    let data = Data(value.utf8)
    guard !data.isEmpty && data.count <= 64 * 1024 else { throw Failure.invalidPayload }
    let changes: [String: Any] = [
      kSecValueData as String: data,
      kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
    ]
    var status = SecItemUpdate(query as CFDictionary, changes as CFDictionary)
    if status == errSecItemNotFound {
      let add = query.merging(changes) { _, value in value }
      status = SecItemAdd(add as CFDictionary, nil)
      if status == errSecDuplicateItem {
        status = SecItemUpdate(query as CFDictionary, changes as CFDictionary)
      }
    }
    guard status == errSecSuccess else { throw Failure.os(status) }
  }
  func read() throws -> String? {
    var request = query
    request[kSecReturnData as String] = true
    request[kSecMatchLimit as String] = kSecMatchLimitOne
    var raw: CFTypeRef?
    let status = SecItemCopyMatching(request as CFDictionary, &raw)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess else { throw Failure.os(status) }
    guard let data = raw as? Data, let value = String(data: data, encoding: .utf8) else {
      throw Failure.invalidPayload
    }
    return value
  }
  func erase() throws {
    let status = SecItemDelete(query as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw Failure.os(status)
    }
  }
}
