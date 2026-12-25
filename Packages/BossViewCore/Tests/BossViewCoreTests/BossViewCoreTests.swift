import Testing

@testable import BossViewCore

@Test func versionIsSemantic() {
    let parts = BossViewCore.version.split(separator: ".")
    #expect(parts.count == 3)
    #expect(parts.allSatisfy { Int($0) != nil })
}
