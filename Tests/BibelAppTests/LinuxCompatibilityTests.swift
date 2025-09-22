import XCTest
import Foundation
@testable import BibelApp

final class LinuxCompatibilityTests: XCTestCase {
    func testResourceBundleContainsTestData() throws {
        XCTAssertNotNil(Bundle.module.url(forResource: "TestData", withExtension: "json"))
    }
}

#if !os(macOS)
extension LinuxCompatibilityTests {
    static var allTests: [(String, (LinuxCompatibilityTests) -> () throws -> Void)] {
        [
            ("testResourceBundleContainsTestData", testResourceBundleContainsTestData)
        ]
    }
}
#endif
