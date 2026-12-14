import XCTest
@testable import Peerwerk

final class TunnelStartTests: XCTestCase {
    func testSessionOptionsSurvivePropertyListRoundTrip() throws {
        let ref = UUID().uuidString
        let config = "# München\n[Interface]\n"
        let data = try PropertyListSerialization.data(fromPropertyList: TunnelStart.options(reference: ref, configuration: config),
                                                       format: .binary, options: 0)
        let options = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: NSObject])
        XCTAssertEqual(try TunnelStart.configuration(options, reference: ref), config)
        XCTAssertThrowsError(try TunnelStart.configuration(options, reference: UUID().uuidString))
    }

    func testMissingAndMalformedSessionOptionsFailClosed() {
        let ref = UUID().uuidString
        XCTAssertThrowsError(try TunnelStart.configuration(nil, reference: ref))
        XCTAssertThrowsError(try TunnelStart.configuration(["reference": ref as NSString], reference: ref))
        XCTAssertThrowsError(try TunnelStart.configuration(["reference": ref as NSString, "configuration": Data([255]) as NSData], reference: ref))
        XCTAssertThrowsError(try TunnelStart.configuration(TunnelStart.options(reference: ref, configuration: ""), reference: ref))
    }
}
