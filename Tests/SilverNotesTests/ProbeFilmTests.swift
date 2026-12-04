import XCTest
@testable import SilverNotes

/// Probe film (Dec 4, 2026): the H.264 canvas dimensions
/// must be even — odd sizes round down, even sizes pass
/// through untouched.
final class ProbeFilmTests: XCTestCase {

    func testEvenDimensionRoundsOddDown() {
        XCTAssertEqual(Probe.evenDimension(571), 570)
        XCTAssertEqual(Probe.evenDimension(3), 2)
    }

    func testEvenDimensionPassesEvenThrough() {
        XCTAssertEqual(Probe.evenDimension(1024), 1024)
        XCTAssertEqual(Probe.evenDimension(900), 900)
    }
}
