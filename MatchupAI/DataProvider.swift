import Foundation

// MARK: - Data source abstraction

/// Implement this to plug in real data (a sports API, a CSV you bundle, your own server).
/// The rest of the app only talks to this protocol.
protocol SportsDataProvider {
    func loadDataset(for league: League) async throws -> SportDataset
    func loadUpcoming(for league: League) async throws -> [UpcomingGame]
    func loadBouts() async throws -> [Bout]
}

extension SportsDataProvider {
    /// Providers without a live schedule just return nothing.
    func loadUpcoming(for league: League) async throws -> [UpcomingGame] { [] }
    func loadBouts() async throws -> [Bout] { [] }
}

// MARK: - Sample provider (fictional teams)

/// Generates a deterministic, *fictional* season so the app works out of the box.
/// Teams have hidden strengths, so the model has something real to discover.
struct SampleDataProvider: SportsDataProvider {
    func loadDataset(for league: League) async throws -> SportDataset {
        SampleDataGenerator.generate(sport: league.sport)
    }
}

struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func gaussian() -> Double {
        let u1 = Double.random(in: 1e-12..<1, using: &self)
        let u2 = Double.random(in: 0..<1, using: &self)
        return sqrt(-2 * log(u1)) * cos(2 * Double.pi * u2)
    }

    mutating func poisson(_ lambda: Double) -> Int {
        let limit = exp(-lambda)
        var k = 0
        var p = 1.0
        repeat {
            k += 1
            p *= Double.random(in: 0..<1, using: &self)
        } while p > limit
        return k - 1
    }
}

enum SampleDataGenerator {
    private static let franchises: [(city: String, mascot: String, abbr: String)] = [
        ("Harbor", "Hawks", "HBR"),
        ("Summit", "Wolves", "SMT"),
        ("Riverside", "Rockets", "RVS"),
        ("Lakeshore", "Lions", "LKS"),
        ("Ironwood", "Bears", "IRN"),
        ("Sunset", "Sharks", "SNS"),
        ("Granite", "Giants", "GRN"),
        ("Cedar", "Comets", "CDR")
    ]

    private static let firstNames = [
        "Alex", "Jordan", "Marcus", "Devon", "Tyrese", "Miguel", "Andre", "Luka", "Kai", "Noah",
        "Elijah", "Diego", "Mateo", "Theo", "Isaiah", "Caleb", "Jamal", "Omar", "Felix", "Rowan"
    ]

    private static let lastNames = [
        "Reed", "Carter", "Nguyen", "Alvarez", "Brooks", "Foster", "Ibarra", "Kowalski", "Mbeki", "Okafor",
        "Park", "Quinn", "Rossi", "Sato", "Turner", "Vance", "Whitaker", "Yilmaz", "Zhang", "Holt"
    ]

    static func generate(sport: Sport) -> SportDataset {
        let sportIndex = Sport.allCases.firstIndex(of: sport) ?? 0
        var rng = SeededGenerator(seed: UInt64(sportIndex + 1) &* 7919)
        let n = franchises.count

        let teams = franchises.map {
            Team(id: $0.abbr, name: "\($0.city) \($0.mascot)", abbreviation: $0.abbr, sport: sport)
        }

        // Hidden "true quality" per team.
        var quality: [Double] = []
        for _ in 0..<n { quality.append(rng.gaussian()) }

        // Double round-robin, shuffled, spread over the last ~110 days.
        var pairs: [(Int, Int)] = []
        for _ in 0..<2 {
            for i in 0..<n {
                for j in 0..<n where i != j {
                    pairs.append((i, j))
                }
            }
        }
        pairs.shuffle(using: &rng)

        let homeBoost = sport.homeAdvantageElo / sport.eloPerMarginPoint
        let now = Date()
        var games: [Game] = []

        for (index, pair) in pairs.enumerated() {
            let (i, j) = pair
            let daysAgo = 110.0 * (1.0 - Double(index) / Double(pairs.count)) + 3.0
            let date = now.addingTimeInterval(-daysAgo * 86_400)

            let expectedMargin = (quality[i] - quality[j]) * sport.sampleQualityScale + homeBoost
            var homeMean = sport.typicalScorePerTeam + expectedMargin / 2
            var awayMean = sport.typicalScorePerTeam - expectedMargin / 2

            var homeScore = 0
            var awayScore = 0
            if sport.lowScoring {
                homeMean = max(homeMean, 0.2)
                awayMean = max(awayMean, 0.2)
                homeScore = rng.poisson(homeMean)
                awayScore = rng.poisson(awayMean)
            } else {
                homeScore = max(0, Int((homeMean + rng.gaussian() * sport.scoreSD).rounded()))
                awayScore = max(0, Int((awayMean + rng.gaussian() * sport.scoreSD).rounded()))
            }
            if homeScore == awayScore && !sport.allowsDraws {
                if homeMean >= awayMean { homeScore += 1 } else { awayScore += 1 }
            }

            games.append(Game(id: "g\(index)",
                              date: date,
                              homeTeamID: teams[i].id,
                              awayTeamID: teams[j].id,
                              homeScore: homeScore,
                              awayScore: awayScore))
        }

        // Rosters: strong teams get stronger players; the best player leads.
        var players: [Player] = []
        for (teamIndex, team) in teams.enumerated() {
            for k in 0..<sport.rosterSize {
                let base = 60 + quality[teamIndex] * 5
                var rating = base + 22 - Double(k) * 3.4 + rng.gaussian() * 3
                rating = min(max(rating, 35), 99)
                let first = firstNames[Int.random(in: 0..<firstNames.count, using: &rng)]
                let last = lastNames[Int.random(in: 0..<lastNames.count, using: &rng)]
                let available = k == 0 || Double.random(in: 0..<1, using: &rng) > 0.06
                players.append(Player(id: "\(team.id)-\(k)",
                                      teamID: team.id,
                                      name: "\(first) \(last)",
                                      position: sport.positions[k % sport.positions.count],
                                      rating: Int(rating.rounded()),
                                      isAvailable: available))
            }
        }

        return SportDataset(teams: teams, games: games, players: players)
    }
}
