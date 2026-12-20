import Foundation

// MARK: - Sport configuration

/// Per-sport tuning constants. These are sensible starting points, not gospel;
/// tweak them (or back-test them with real data) to improve accuracy.
enum Sport: String, CaseIterable, Codable, Identifiable {
    case basketball, football, soccer, hockey, baseball

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .basketball: return "Basketball"
        case .football: return "Football"
        case .soccer: return "Soccer"
        case .hockey: return "Hockey"
        case .baseball: return "Baseball"
        }
    }

    var symbol: String {
        switch self {
        case .basketball: return "basketball.fill"
        case .football: return "football.fill"
        case .soccer: return "soccerball"
        case .hockey: return "figure.hockey"
        case .baseball: return "baseball.fill"
        }
    }

    /// What one unit of scoring is called in this sport.
    var scoreUnit: String {
        switch self {
        case .basketball, .football: return "pts"
        case .soccer, .hockey: return "goals"
        case .baseball: return "runs"
        }
    }

    /// Elo K-factor: how quickly ratings react to a result.
    var kFactor: Double {
        switch self {
        case .basketball: return 20
        case .football: return 20
        case .soccer: return 24
        case .hockey: return 12
        case .baseball: return 8
        }
    }

    /// Home-field advantage expressed in Elo points.
    var homeAdvantageElo: Double {
        switch self {
        case .basketball: return 100
        case .football: return 65
        case .soccer: return 80
        case .hockey: return 50
        case .baseball: return 35
        }
    }

    /// Roughly how many Elo points equal one point/goal/run of expected margin.
    var eloPerMarginPoint: Double {
        switch self {
        case .basketball: return 28
        case .football: return 25
        case .soccer: return 100
        case .hockey: return 90
        case .baseball: return 65
        }
    }

    /// How many of a team's best available players feed the player-strength signal.
    var rosterSlotsConsidered: Int {
        switch self {
        case .basketball: return 8
        case .football: return 10
        case .soccer: return 11
        case .hockey: return 10
        case .baseball: return 10
        }
    }

    var allowsDraws: Bool { self == .soccer }

    var lowScoring: Bool {
        switch self {
        case .soccer, .hockey, .baseball: return true
        case .basketball, .football: return false
        }
    }

    // MARK: Sample-data generation settings

    var typicalScorePerTeam: Double {
        switch self {
        case .basketball: return 112
        case .football: return 23
        case .soccer: return 1.4
        case .hockey: return 3.0
        case .baseball: return 4.5
        }
    }

    var scoreSD: Double {
        switch self {
        case .basketball: return 8.5
        case .football: return 9.2
        default: return 0
        }
    }

    var sampleQualityScale: Double {
        switch self {
        case .basketball: return 5
        case .football: return 4.5
        case .soccer: return 0.5
        case .hockey: return 0.5
        case .baseball: return 0.7
        }
    }

    var rosterSize: Int { rosterSlotsConsidered + 2 }

    var positions: [String] {
        switch self {
        case .basketball: return ["PG", "SG", "SF", "PF", "C"]
        case .football: return ["QB", "RB", "WR", "TE", "OL", "DL", "LB", "CB", "S"]
        case .soccer: return ["GK", "DF", "MF", "FW"]
        case .hockey: return ["C", "LW", "RW", "D", "G"]
        case .baseball: return ["SP", "RP", "C", "1B", "2B", "SS", "3B", "OF"]
        }
    }
}

// MARK: - Real leagues

/// A real league the app can load. Each one maps onto a `Sport` for model tuning.
enum League: String, CaseIterable, Identifiable {
    case nba, wnba, nfl, mlb, nhl
    case epl, laLiga, bundesliga, serieA, ligue1, mls, ucl

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .nba: return "NBA"
        case .wnba: return "WNBA"
        case .nfl: return "NFL"
        case .mlb: return "MLB"
        case .nhl: return "NHL"
        case .epl: return "Premier League"
        case .laLiga: return "La Liga"
        case .bundesliga: return "Bundesliga"
        case .serieA: return "Serie A"
        case .ligue1: return "Ligue 1"
        case .mls: return "MLS"
        case .ucl: return "Champions League"
        }
    }

    var sport: Sport {
        switch self {
        case .nba, .wnba: return .basketball
        case .nfl: return .football
        case .mlb: return .baseball
        case .nhl: return .hockey
        case .epl, .laLiga, .bundesliga, .serieA, .ligue1, .mls, .ucl: return .soccer
        }
    }

    /// Path segment used by ESPN's public API.
    var espnPath: String {
        switch self {
        case .nba: return "basketball/nba"
        case .wnba: return "basketball/wnba"
        case .nfl: return "football/nfl"
        case .mlb: return "baseball/mlb"
        case .nhl: return "hockey/nhl"
        case .epl: return "soccer/eng.1"
        case .laLiga: return "soccer/esp.1"
        case .bundesliga: return "soccer/ger.1"
        case .serieA: return "soccer/ita.1"
        case .ligue1: return "soccer/fra.1"
        case .mls: return "soccer/usa.1"
        case .ucl: return "soccer/uefa.champions"
        }
    }
}

// MARK: - Core data

struct Team: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let abbreviation: String
    let sport: Sport
}

struct Player: Identifiable, Codable, Hashable {
    var id: String
    var teamID: String
    var name: String
    var position: String
    /// Overall quality on a 0-99 scale. Map whatever stat you have (PER, WAR,
    /// EPA, ratings from a video game, your own scouting) onto this scale.
    var rating: Int
    var isAvailable: Bool = true
    /// Injury report status such as "Out" or "Day-To-Day"; nil when healthy.
    var injuryNote: String? = nil
}

struct Game: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var date: Date
    var homeTeamID: String
    var awayTeamID: String
    var homeScore: Int
    var awayScore: Int
    var neutralSite: Bool = false
}

/// A game that hasn't finished: scheduled or in progress.
struct UpcomingGame: Identifiable, Hashable {
    let id: String
    let date: Date
    let homeTeamID: String
    let awayTeamID: String
    let homeName: String
    let awayName: String
    let homeAbbr: String
    let awayAbbr: String
    let homeLogo: String?
    let awayLogo: String?
    let homeColor: String?
    let awayColor: String?
    let statusText: String
    let isLive: Bool
    let homeScore: Int?
    let awayScore: Int?
    /// Sportsbook line as ESPN reports it (for example "BOS -5.5 · O/U 221.5"), if any.
    let marketLine: String?
}

/// Everything a data provider hands back for one sport.
struct SportDataset {
    var teams: [Team]
    var games: [Game]
    var players: [Player]
}

// MARK: - Prediction output

enum DataQuality: String {
    case low, medium, high

    var label: String {
        switch self {
        case .low: return "Low confidence in data"
        case .medium: return "Moderate amount of data"
        case .high: return "Plenty of data"
        }
    }
}

struct PredictionFactor: Identifiable {
    var id: String { name }
    let name: String
    let symbol: String
    /// Edge in the sport's score unit. Positive favors the home team.
    let homeEdge: Double
    let detail: String
}

struct Prediction {
    let homeTeamID: String
    let awayTeamID: String
    let homeWinProbability: Double
    let projectedHomeScore: Double
    let projectedAwayScore: Double
    let factors: [PredictionFactor]
    let dataQuality: DataQuality
    let notes: [String]

    var awayWinProbability: Double { 1 - homeWinProbability }
    var projectedMargin: Double { projectedHomeScore - projectedAwayScore }
}


// MARK: - Combat sports

struct Fighter: Hashable {
    let id: String
    let name: String
    let wins: Int?
    let losses: Int?
    let draws: Int?
    let headshot: String?
    let isWinner: Bool

    var fights: Int { (wins ?? 0) + (losses ?? 0) + (draws ?? 0) }

    var record: String? {
        guard let wins, let losses else { return nil }
        return "\(wins)-\(losses)-\(draws ?? 0)"
    }

    var initials: String {
        name.split(separator: " ").compactMap { $0.first }.prefix(2).map { String($0) }.joined().uppercased()
    }

    var lastName: String {
        name.split(separator: " ").last.map(String.init) ?? name
    }
}

/// One fight on a card.
struct Bout: Identifiable, Hashable {
    let id: String
    let promotion: String
    let eventName: String
    let date: Date
    let weightClass: String?
    let scheduledRounds: Int?
    let statusText: String
    let isLive: Bool
    let isFinished: Bool
    let fighterA: Fighter
    let fighterB: Fighter
    let marketLine: String?
}
