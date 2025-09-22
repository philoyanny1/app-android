import XCTest
import OSLog
import Foundation
@testable import BibelApp

let logger: Logger = Logger(subsystem: "BibelApp", category: "Tests")

@available(macOS 13, *)
final class BibelAppTests: XCTestCase {

    func testBibelApp() throws {
        logger.log("running testBibelApp")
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
