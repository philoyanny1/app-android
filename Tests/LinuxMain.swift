import XCTest

@testable import BibelAppTests

var tests = [XCTestCaseEntry]()
#if !os(macOS)
tests += allTests()
#endif

XCTMain(tests)
