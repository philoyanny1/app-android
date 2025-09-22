import XCTest
import Foundation
@testable import BibelApp

final class BibelAppTests: XCTestCase {

    func testBibelApp() throws {
        print("running testBibelApp")
        XCTAssertEqual(1 + 2, 3, "basic test")
    }

    func testDecodeType() throws {
        // load the TestData.json file from the Resources folder and decode it into a struct
        let resourceURL: URL = try XCTUnwrap(Bundle.module.url(forResource: "TestData", withExtension: "json"))
        let testData = try JSONDecoder().decode(TestData.self, from: Data(contentsOf: resourceURL))
        XCTAssertEqual("BibelApp", testData.testModuleName)
    }

}

struct TestData : Codable, Hashable {
    var testModuleName: String
}

#if !os(macOS)
extension BibelAppTests {
    static var allTests: [(String, (BibelAppTests) -> () throws -> Void)] {
        [
            ("testBibelApp", testBibelApp),
            ("testDecodeType", testDecodeType)
        ]
    }
}
#endif
