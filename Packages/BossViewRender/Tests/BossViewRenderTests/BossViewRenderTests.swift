import BossViewCore
import Testing

@testable import BossViewRender

@Test func linksAgainstCore() {
    #expect(BossViewRender.coreVersion == BossViewCore.version)
}
