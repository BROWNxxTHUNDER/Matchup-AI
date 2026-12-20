import XCTest
@testable import MatchupAI

final class PredictionEngineTests: XCTestCase {
    private let sport = Sport.basketball

    private func makeGame(_ index: Int, aHome: Bool, aScore: Int, bScore: Int) -> Game {
        Game(id: "g\(index)",
             date: Date(timeIntervalSince1970: Double(index) * 86_400),
             homeTeamID: aHome ? "A" : "B",
             awayTeamID: aHome ? "B" : "A",
             homeScore: aHome ? aScore : bScore,
             awayScore: aHome ? bScore : aScore)
    }

    private func makeState(afterAWins count: Int) -> ModelState {
        var state = ModelState(sport: sport)
        for i in 0..<count {
            state.record(makeGame(i, aHome: i % 2 == 0, aScore: 110, bScore: 100))
        }
        return state
    }

    private func roster(teamID: String, ratings: [Int], outIndexes: Set<Int> = []) -> [Player] {
        ratings.enumerated().map { index, rating in
            Player(id: "\(teamID)-\(index)",
                   teamID: teamID,
                   name: "Player \(index)",
                   position: "G",
                   rating: rating,
                   isAvailable: !outIndexes.contains(index))
        }
    }

    func testHomeAdvantageWithNoHistory() {
        let state = ModelState(sport: sport)
        let home = state.predict(homeID: "A", awayID: "B", homePlayers: [], awayPlayers: [], neutralSite: false)
        XCTAssertGreaterThan(home.homeWinProbability, 0.5)

        let neutral = state.predict(homeID: "A", awayID: "B", homePlayers: [], awayPlayers: [], neutralSite: true)
        XCTAssertEqual(neutral.homeWinProbability, 0.5, accuracy: 1e-9)
    }

    func testProbabilitiesStayInRangeAndSumToOne() {
        let state = makeState(afterAWins: 12)
        let prediction = state.predict(homeID: "A", awayID: "B", homePlayers: [], awayPlayers: [], neutralSite: false)
        XCTAssertGreaterThan(prediction.homeWinProbability, 0)
        XCTAssertLessThan(prediction.homeWinProbability, 1)
        XCTAssertEqual(prediction.homeWinProbability + prediction.awayWinProbability, 1, accuracy: 1e-9)
    }

    func testTeamThatKeepsWinningIsFavoredEvenOnTheRoad() {
        let state = makeState(afterAWins: 10)
        let aAtHome = state.predict(homeID: "A", awayID: "B", homePlayers: [], awayPlayers: [], neutralSite: false)
        let aOnRoad = state.predict(homeID: "B", awayID: "A", homePlayers: [], awayPlayers: [], neutralSite: false)
        XCTAssertGreaterThan(aAtHome.homeWinProbability, 0.5)
        XCTAssertLessThan(aOnRoad.homeWinProbability, 0.5)
    }

    func testInjuryToBestPlayerLowersWinProbability() {
        let state = ModelState(sport: sport)
        let ratings = [90, 80, 70, 65, 60, 55, 50, 45, 42, 40]
        let opponent = roster(teamID: "B", ratings: ratings)

        let healthy = state.predict(homeID: "A", awayID: "B",
                                    homePlayers: roster(teamID: "A", ratings: ratings),
                                    awayPlayers: opponent, neutralSite: false)
        let starOut = state.predict(homeID: "A", awayID: "B",
                                    homePlayers: roster(teamID: "A", ratings: ratings, outIndexes: [0]),
                                    awayPlayers: opponent, neutralSite: false)
        XCTAssertLessThan(starOut.homeWinProbability, healthy.homeWinProbability)
    }

    func testPlayerStrengthFillsMissingSlotsWithReplacementLevel() throws {
        let players = roster(teamID: "A", ratings: [80, 80], outIndexes: [])
        let strength = try XCTUnwrap(ModelState.playerStrength(players, slots: 5))
        XCTAssertLessThan(strength, 80)
        XCTAssertGreaterThan(strength, ModelState.replacementLevel)
    }

    func testBacktesterNeedsEnoughGames() {
        let games = (0..<10).map { makeGame($0, aHome: true, aScore: 100, bScore: 90) }
        XCTAssertNil(Backtester.run(games: games, sport: sport, weights: ModelWeights(), warmup: 30))
    }

    func testSampleDataIsDeterministicInShape() {
        let first = SampleDataGenerator.generate(sport: .basketball)
        let second = SampleDataGenerator.generate(sport: .basketball)
        XCTAssertEqual(first.teams.count, second.teams.count)
        XCTAssertEqual(first.games.map { $0.homeScore }, second.games.map { $0.homeScore })
    }
}
