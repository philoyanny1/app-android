import XCTest

#if !os(macOS)
public func allTests() -> [XCTestCaseEntry] {
    [
        testCase(BibelAppTests.allTests),
        testCase(LinuxCompatibilityTests.allTests)
    ]
}
#endif
