import XCTest
@testable import PaulincheCLI

final class RenderTimeOptionTests: XCTestCase {
    func testInvalidTimesAreErrorsInsteadOfTrapsOrDefaults() {
        for flag in ["--seconds", "--trim"] {
            for value in ["nan", "inf", "-inf", "-1", "1e300", "garbage", "--stems"] {
                XCTAssertThrowsError(try renderTimeOption(flag, in: [flag, value], defaultValue: 600), "\(flag) \(value)")
            }
            XCTAssertThrowsError(try renderTimeOption(flag, in: [flag], defaultValue: 600))
        }
        XCTAssertThrowsError(try renderTimeOption("--seconds", in: ["--seconds", "0"], defaultValue: 600))
    }

    func testValidTimesAndAbsentOptions() throws {
        XCTAssertEqual(try renderTimeOption("--seconds", in: [], defaultValue: 600), 600)
        XCTAssertEqual(try renderTimeOption("--seconds", in: ["--seconds", "0.25"], defaultValue: 600), 0.25)
        XCTAssertEqual(try renderTimeOption("--trim", in: ["--trim", "0"], defaultValue: 0), 0)
        XCTAssertEqual(try renderTimeOption("--trim", in: ["--trim", "1.5"], defaultValue: 0), 1.5)
    }
}
