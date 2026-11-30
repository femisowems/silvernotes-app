import XCTest
@testable import SilverNotes

/// The updater's digest gate (v0.7.7 hardening): the pure decision
/// that stands between a downloaded zip and an install. No network,
/// no real downloads — the gate takes the two digest strings and
/// answers verified / refused.
final class UpdateCheckerTests: XCTestCase {

    func testDigestGateAcceptsMatchingDigest() {
        XCTAssertEqual(UpdateDigestGate.decision(publishedDigest: "abc123", computedDigest: "abc123"),
                       .verified)
    }

    func testDigestGateComparisonIsCaseInsensitive() {
        XCTAssertEqual(UpdateDigestGate.decision(publishedDigest: "ABC123", computedDigest: "abc123"),
                       .verified)
        XCTAssertEqual(UpdateDigestGate.decision(publishedDigest: "abc123", computedDigest: "ABC123"),
                       .verified)
    }

    func testDigestGateRefusesMismatch() {
        guard case .refused = UpdateDigestGate.decision(publishedDigest: "abc123", computedDigest: "def456") else {
            XCTFail("a mismatched digest must refuse the install")
            return
        }
    }

    func testDigestGateRefusesMissingDigest() {
        // The pre-v0.7.7 hole: a release that published no digest was
        // installed with no verification at all. It now refuses.
        guard case .refused = UpdateDigestGate.decision(publishedDigest: nil, computedDigest: "abc123") else {
            XCTFail("a release with no digest must refuse the install")
            return
        }
        guard case .refused = UpdateDigestGate.decision(publishedDigest: "", computedDigest: "abc123") else {
            XCTFail("an empty digest must refuse the install")
            return
        }
    }

    func testDigestGateRefusesUncomputableDigest() {
        guard case .refused = UpdateDigestGate.decision(publishedDigest: "abc123", computedDigest: nil) else {
            XCTFail("a download whose digest cannot be computed must refuse the install")
            return
        }
    }
}
