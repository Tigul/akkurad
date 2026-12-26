import XCTest
@testable import RadProtokoll

final class RangeTests: XCTestCase {
    /// Fährt in 100-m-Schritten; das Rad meldet ganze Prozent.
    func ride(_ e: inout RangeEstimator, from km: Double, _ distance: Double,
              battery: Double, perKm: Double) -> (km: Double, battery: Double) {
        for i in 0...Int(distance * 10) {
            let d = Double(i) / 10
            e.add(battery: Int((battery - d * perKm).rounded()), odometerKm: km + d)
        }
        return (km + distance, battery - distance * perKm)
    }

    func testWaitsForEnoughRiding() {
        var e = RangeEstimator()
        _ = ride(&e, from: 100, 4, battery: 90, perKm: 2)
        XCTAssertNil(e.rangeKm(battery: 82))
        _ = ride(&e, from: 104, 2, battery: 82, perKm: 2)
        XCTAssertEqual(e.rangeKm(battery: 78)!, 39, accuracy: 4)
    }

    func testChargingDoesNotCount() {
        var e = RangeEstimator()
        let a = ride(&e, from: 100, 10, battery: 60, perKm: 2)
        _ = ride(&e, from: a.km, 10, battery: 100, perKm: 2)
        XCTAssertEqual(e.percentPerKm!, 2, accuracy: 0.1)
    }

    func testDropWhileParkedDoesNotCount() {
        var e = RangeEstimator()
        let a = ride(&e, from: 100, 10, battery: 90, perKm: 1)
        _ = ride(&e, from: a.km, 10, battery: 74, perKm: 1)
        XCTAssertEqual(e.percentPerKm!, 1, accuracy: 0.1)
    }

    func testAdaptsToWinter() {
        var e = RangeEstimator()
        var km = 100.0
        for _ in 0..<5 { km = ride(&e, from: km, 20, battery: 100, perKm: 1.5).km }
        XCTAssertEqual(e.percentPerKm!, 1.5, accuracy: 0.1)
        for _ in 0..<2 { km = ride(&e, from: km, 16, battery: 100, perKm: 2.5).km }
        XCTAssertEqual(e.percentPerKm!, 2.5, accuracy: 0.1)
        XCTAssertLessThan(e.points.count, 80)
    }

    func testSmallJitterCancelsOut() {
        var e = RangeEstimator()
        for i in 0...200 {
            let km = Double(i) / 10
            let jitter = i % 7 == 0 ? 1 : (i % 5 == 0 ? -1 : 0)
            e.add(battery: Int((90 - km * 2).rounded()) + jitter, odometerKm: km)
        }
        XCTAssertEqual(e.percentPerKm!, 2, accuracy: 0.15)
    }

    func testOtherBikeStartsOver() {
        var e = RangeEstimator()
        _ = ride(&e, from: 1000, 10, battery: 90, perKm: 2)
        e.add(battery: 50, odometerKm: 20)
        XCTAssertNil(e.percentPerKm)
    }

    func testSurvivesSaving() throws {
        var e = RangeEstimator()
        _ = ride(&e, from: 100, 10, battery: 90, perKm: 2)
        XCTAssertEqual(try JSONDecoder().decode(RangeEstimator.self, from: JSONEncoder().encode(e)), e)
    }
}
