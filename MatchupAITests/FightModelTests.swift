import XCTest
@testable import MatchupAI

final class FightModelTests: XCTestCase {
    private func fighter(_ name: String, _ wins: Int, _ losses: Int, _ draws: Int = 0) -> Fighter {
        Fighter(id: name, name: name, wins: wins, losses: losses, draws: draws, headshot: nil, isWinner: false)
    }

    func testBetterRecordIsFavored() throws {
        let result = try XCTUnwrap(FightModel.predict(fighter("A", 25, 3), fighter("B", 15, 8)))
        XCTAssertGreaterThan(result.probabilityA, 0.5)
        XCTAssertEqual(result.probabilityA + result.probabilityB, 1, accuracy: 1e-9)
    }

    func testIdenticalRecordsAreEven() throws {
        let result = try XCTUnwrap(FightModel.predict(fighter("A", 10, 2), fighter("B", 10, 2)))
        XCTAssertEqual(result.probabilityA, 0.5, accuracy: 1e-9)
    }

    func testSmallSampleIsPulledTowardEven() throws {
        let prospect = try XCTUnwrap(FightModel.predict(fighter("P", 3, 0), fighter("V", 20, 5)))
        let veteran = try XCTUnwrap(FightModel.predict(fighter("V", 20, 5), fighter("P", 3, 0)))
        XCTAssertGreaterThan(veteran.probabilityA, prospect.probabilityA)
        XCTAssertTrue(prospect.limitedData)
    }

    func testConfidenceIsCapped() throws {
        let result = try XCTUnwrap(FightModel.predict(fighter("A", 60, 0), fighter("B", 0, 40)))
        XCTAssertLessThanOrEqual(result.probabilityA, FightModel.maxConfidence)
    }

    func testMissingRecordGivesNoPrediction() {
        let unknown = Fighter(id: "U", name: "U", wins: nil, losses: nil, draws: nil, headshot: nil, isWinner: false)
        XCTAssertNil(FightModel.predict(unknown, fighter("B", 5, 1)))
    }

    func testParsesFightCard() {
        let json: [String: Any] = [
            "events": [[
                "id": "e1",
                "shortName": "UFC Test Night",
                "date": "2026-12-20T23:00Z",
                "competitions": [[
                    "id": "b1",
                    "date": "2026-12-20T23:00Z",
                    "type": ["text": "Lightweight"],
                    "status": ["type": ["state": "pre", "shortDetail": "12/20 - 3:00 PM PST"]],
                    "competitors": [
                        ["id": "1", "order": 2, "records": [["summary": "10-2-0"]], "athlete": ["id": "1", "displayName": "Blue Corner"]],
                        ["id": "2", "order": 1, "records": [["summary": "18-4-1"]], "athlete": ["id": "2", "displayName": "Red Corner"]]
                    ]
                ]]
            ]]
        ]
        let now = ISO8601DateFormatter().date(from: "2026-12-20T12:00:00Z")!
        let bouts = ESPNProvider.parseBouts(json, promotion: "UFC", now: now)
        XCTAssertEqual(bouts.count, 1)
        XCTAssertEqual(bouts.first?.fighterA.name, "Red Corner")
        XCTAssertEqual(bouts.first?.fighterA.record, "18-4-1")
        XCTAssertEqual(bouts.first?.weightClass, "Lightweight")
    }
}
