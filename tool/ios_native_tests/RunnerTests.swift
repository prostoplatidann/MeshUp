// Installed by the simulator workflow *only* into a freshly generated test host.
import Foundation
import Testing
// The test runner prepends the exact SessionVault.swift source.

struct MeshUpSessionVaultTests {
  @Test func roundTripAndIdempotentErase() throws {
    // Separate service; never reads/writes any diary session under test.
    let vault = SessionVault(service: "meshup.test." + UUID().uuidString)
    defer { try? vault.erase() }
    #expect(try vault.read() == nil)
    try vault.write("synthetic-v1")
    #expect(try vault.read() == "synthetic-v1")
    try vault.write("synthetic-v2")
    #expect(try vault.read() == "synthetic-v2")
    #expect(throws: SessionVault.Failure.self) { try vault.write("") }
    #expect(throws: SessionVault.Failure.self) { try vault.write(String(repeating: "x", count: 65537)) }
    #expect(try vault.read() == "synthetic-v2")
    try vault.erase()
    try vault.erase()
    #expect(try vault.read() == nil)
  }
}
