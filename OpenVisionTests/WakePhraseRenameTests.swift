// Wake phrase migration for the Jarvis rename.

import XCTest
@testable import OpenVision

final class WakePhraseRenameTests: XCTestCase {

    func testOldDefaultWakePhraseBecomesJarvis() {
        XCTAssertEqual(WakePhraseRename.migrated("Ok Vision"), "Jarvis")
    }

    func testCustomWakePhraseStaysUnchanged() {
        XCTAssertEqual(WakePhraseRename.migrated("Hey Jarvis"), "Hey Jarvis")
    }

    func testJarvisWakePhraseStaysJarvis() {
        XCTAssertEqual(WakePhraseRename.migrated("Jarvis"), "Jarvis")
    }
}
