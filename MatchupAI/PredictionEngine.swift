import Foundation

// MARK: - Settings

/// How much each signal counts. Weights are renormalised over the signals that
/// actually have data, so they don't need to add up to 1.
struct ModelWeights: Codable, Equatable {
    var elo = 0.40
    var form = 0.25
    var players = 0.25
    var headToHead = 0.10
}

// MARK: - Per-team running state

struct TeamRecord {
    var elo = 1500.0
    /// Chronological margins from this team's point of view (positive = won).
    var margins: [Double] = []
    var gamesPlayed = 0
    var pointsFor = 0.0
    var pointsAgainst = 0.0

    var avgFor: Double? { gamesPlayed > 0 ? pointsFor / Double(gamesPlayed) : nil }
    var avgAgainst: Double? { gamesPlayed > 0 ? pointsAgainst / Double(gamesPlayed) : nil }

    mutating func apply(pointsFor scored: Double, against conceded: Double) {
        margins.append(scored - conceded)
        gamesPlayed += 1
        pointsFor += scored
        pointsAgainst += conceded
    }
}

// MARK: - Model

/// Feed games in chronological order with `record(_:)`, then ask for predictions.
/// It blends four signals, each converted to "Elo points of advantage for the home team":
///   1. Elo rating built from every past result (with margin-of-victory scaling)
///   2. Recent form: recency-weighted average margin over the last games
///   3. Player strength: weighted average of the best *available* players
///   4. Head-to-head: recent meetings between these two teams (shrunk toward 50/50)
/// Home advantage is added after blending so it is never diluted.
struct ModelState {
    static let formWindow = 10
    static let formDecay = 0.9
    static let headToHeadWindow = 8
    static let replacementLevel = 40.0
    static let eloPerRatingPoint = 8.0

    let sport: Sport
    var weights: ModelWeights
    private var teams: [String: TeamRecord] = [:]
    private var meetings: [String: [Game]] = [:]

    init(sport: Sport, weights: ModelWeights = ModelWeights()) {
        self.sport = sport
        self.weights = weights
    }

    // MARK: Helpers

    static func winProbability(eloDifference: Double) -> Double {
        1.0 / (1.0 + pow(10.0, -eloDifference / 400.0))
    }

    private static func pairKey(_ a: String, _ b: String) -> String {
        a < b ? "\(a)|\(b)" : "\(b)|\(a)"
    }

    func elo(for teamID: String) -> Double {
        teams[teamID]?.elo ?? 1500
    }

    // MARK: Learning from results

    mutating func record(_ game: Game) {
        var home = teams[game.homeTeamID] ?? TeamRecord()
        var away = teams[game.awayTeamID] ?? TeamRecord()

        let homePts = Double(game.homeScore)
        let awayPts = Double(game.awayScore)
        let margin = homePts - awayPts
        let homeAdv = game.neutralSite ? 0 : sport.homeAdvantageElo

        let expectedHome = Self.winProbability(eloDifference: home.elo - away.elo + homeAdv)
        let actualHome: Double = margin > 0 ? 1 : (margin < 0 ? 0 : 0.5)

        // Bigger wins move ratings more, but blowouts by favorites are discounted.
        var multiplier = 1.0
        if margin != 0 {
            let winnerDiff = margin > 0
                ? (home.elo + homeAdv - away.elo)
                : (away.elo - home.elo - homeAdv)
            multiplier = log(abs(margin) + 1) * 2.2 / (0.001 * max(winnerDiff, -500) + 2.2)
        }

        let delta = sport.kFactor * multiplier * (actualHome - expectedHome)
        home.elo += delta
        away.elo -= delta

        home.apply(pointsFor: homePts, against: awayPts)
        away.apply(pointsFor: awayPts, against: homePts)

        teams[game.homeTeamID] = home
        teams[game.awayTeamID] = away
        meetings[Self.pairKey(game.homeTeamID, game.awayTeamID), default: []].append(game)
    }

    // MARK: Individual signals

    /// Recency-weighted average margin, shrunk toward 0 when there are few games.
    private func formRating(_ record: TeamRecord) -> Double? {
        let recent = record.margins.suffix(Self.formWindow)
        guard !recent.isEmpty else { return nil }
        var numerator = 0.0
        var denominator = 0.0
        var weight = 1.0
        for margin in recent.reversed() {
            numerator += weight * margin
            denominator += weight
            weight *= Self.formDecay
        }
        let n = Double(recent.count)
        return (numerator / denominator) * (n / (n + 4))
    }

    /// Weighted average of the top-N available players (best player counts most).
    /// Missing slots are filled with a replacement-level player, so an injury hurts.
    static func playerStrength(_ players: [Player], slots: Int) -> Double? {
        guard !players.isEmpty else { return nil }
        let available = players.filter { $0.isAvailable }.map { Double($0.rating) }.sorted(by: >)
        var total = 0.0
        var weightSum = 0.0
        var weight = 1.0
        for i in 0..<slots {
            let rating = i < available.count ? available[i] : replacementLevel
            total += weight * rating
            weightSum += weight
            weight *= 0.85
        }
        return total / weightSum
    }

    private func headToHead(homeID: String, awayID: String) -> (eloDiff: Double, games: Int, homeWins: Double)? {
        guard let list = meetings[Self.pairKey(homeID, awayID)], !list.isEmpty else { return nil }
        let recent = list.suffix(Self.headToHeadWindow)
        var homeWins = 0.0
        for game in recent {
            let diff = Double(game.homeScore - game.awayScore)
            let marginForHome = game.homeTeamID == homeID ? diff : -diff
            homeWins += marginForHome > 0 ? 1 : (marginForHome < 0 ? 0 : 0.5)
        }
        let n = Double(recent.count)
        let shrunk = (homeWins + 2.0) / (n + 4.0) // prior worth 4 games at 50/50
        let eloDiff = 400.0 * log10(shrunk / (1.0 - shrunk))
        return (eloDiff, recent.count, homeWins)
    }

    // MARK: Prediction

    private struct Component {
        let name: String
        let symbol: String
        let weight: Double
        let eloDiff: Double
        let detail: String
    }

    func predict(homeID: String,
                 awayID: String,
                 homePlayers: [Player],
                 awayPlayers: [Player],
                 neutralSite: Bool) -> Prediction {
        let home = teams[homeID] ?? TeamRecord()
        let away = teams[awayID] ?? TeamRecord()
        let perPoint = sport.eloPerMarginPoint

        var components: [Component] = []
        var notes: [String] = []

        components.append(Component(
            name: "Team rating (Elo)",
            symbol: "chart.line.uptrend.xyaxis",
            weight: weights.elo,
            eloDiff: home.elo - away.elo,
            detail: "Elo \(Int(home.elo.rounded())) vs \(Int(away.elo.rounded()))"))

        if let homeForm = formRating(home), let awayForm = formRating(away) {
            components.append(Component(
                name: "Recent form",
                symbol: "flame",
                weight: weights.form,
                eloDiff: (homeForm - awayForm) * perPoint,
                detail: "Avg margin \(Self.signed(homeForm)) vs \(Self.signed(awayForm)) over recent games"))
        } else {
            notes.append("Not enough recent games to measure form.")
        }

        let slots = sport.rosterSlotsConsidered
        if let homeStrength = Self.playerStrength(homePlayers, slots: slots),
           let awayStrength = Self.playerStrength(awayPlayers, slots: slots) {
            let homeOut = homePlayers.filter { !$0.isAvailable }.count
            let awayOut = awayPlayers.filter { !$0.isAvailable }.count
            var detail = "Top-\(slots) rating \(String(format: "%.1f", homeStrength)) vs \(String(format: "%.1f", awayStrength))"
            if homeOut + awayOut > 0 {
                detail += " (out: \(homeOut) home, \(awayOut) away)"
            }
            components.append(Component(
                name: "Player strength",
                symbol: "person.3.fill",
                weight: weights.players,
                eloDiff: (homeStrength - awayStrength) * Self.eloPerRatingPoint,
                detail: detail))
        } else {
            notes.append("No player data, so rosters were ignored.")
        }

        if let h2h = headToHead(homeID: homeID, awayID: awayID) {
            components.append(Component(
                name: "Head-to-head",
                symbol: "arrow.left.arrow.right",
                weight: weights.headToHead,
                eloDiff: h2h.eloDiff,
                detail: "Home side took \(String(format: "%g", h2h.homeWins)) of the last \(h2h.games) meetings"))
        } else {
            notes.append("These teams have no recorded meetings.")
        }

        let totalWeight = components.reduce(0.0) { $0 + max($1.weight, 0) }
        var factors: [PredictionFactor] = []
        var blended = 0.0
        for component in components {
            let share = totalWeight > 0 ? max(component.weight, 0) / totalWeight : 0
            let contribution = share * component.eloDiff
            blended += contribution
            factors.append(PredictionFactor(
                name: component.name,
                symbol: component.symbol,
                homeEdge: contribution / perPoint,
                detail: component.detail))
        }

        let homeAdv = neutralSite ? 0 : sport.homeAdvantageElo
        if !neutralSite {
            factors.append(PredictionFactor(
                name: "Home advantage",
                symbol: "house.fill",
                homeEdge: homeAdv / perPoint,
                detail: "Playing at home"))
        }

        let totalDiff = blended + homeAdv
        let probability = min(max(Self.winProbability(eloDifference: totalDiff), 0.02), 0.98)
        let margin = totalDiff / perPoint

        // Projected score: blend each side's offense with the other's defense,
        // then shift so the gap matches the projected margin.
        let league = sport.typicalScorePerTeam
        let homeBase = ((home.avgFor ?? league) + (away.avgAgainst ?? league)) / 2
        let awayBase = ((away.avgFor ?? league) + (home.avgAgainst ?? league)) / 2
        let totalPoints = homeBase + awayBase
        let projectedHome = max(totalPoints / 2 + margin / 2, 0)
        let projectedAway = max(totalPoints / 2 - margin / 2, 0)

        let minGames = min(home.gamesPlayed, away.gamesPlayed)
        let quality: DataQuality = minGames < 5 ? .low : (minGames < 15 ? .medium : .high)
        if quality == .low {
            notes.insert("Few games on record, so treat this as a rough guess.", at: 0)
        }
        if sport.allowsDraws {
            notes.append("Win probability counts a draw as half a win.")
        }

        return Prediction(
            homeTeamID: homeID,
            awayTeamID: awayID,
            homeWinProbability: probability,
            projectedHomeScore: projectedHome,
            projectedAwayScore: projectedAway,
            factors: factors,
            dataQuality: quality,
            notes: notes)
    }

    private static func signed(_ value: Double) -> String {
        String(format: "%+.1f", value)
    }
}

// MARK: - Back-testing

struct BacktestResult {
    let gamesEvaluated: Int
    /// Share of games where the model's favorite won.
    let accuracy: Double
    /// Accuracy you'd get by always picking the home team.
    let alwaysHomeAccuracy: Double
    /// Mean squared error of the probabilities. 0 is perfect, 0.25 is a coin flip.
    let brierScore: Double
}

enum Backtester {
    /// Replays history: for each game, predict using only earlier games, then learn from it.
    /// Player data is current-only, so back-tests use Elo, form and head-to-head.
    static func run(games: [Game], sport: Sport, weights: ModelWeights, warmup: Int = 30) -> BacktestResult? {
        let ordered = games.sorted { $0.date < $1.date }
        var state = ModelState(sport: sport, weights: weights)
        var evaluated = 0
        var correct = 0
        var homeWins = 0
        var brier = 0.0

        for (index, game) in ordered.enumerated() {
            if index >= warmup && game.homeScore != game.awayScore {
                let p = state.predict(homeID: game.homeTeamID,
                                      awayID: game.awayTeamID,
                                      homePlayers: [],
                                      awayPlayers: [],
                                      neutralSite: game.neutralSite).homeWinProbability
                let homeWon = game.homeScore > game.awayScore
                evaluated += 1
                if (p >= 0.5) == homeWon { correct += 1 }
                if homeWon { homeWins += 1 }
                let outcome = homeWon ? 1.0 : 0.0
                brier += (p - outcome) * (p - outcome)
            }
            state.record(game)
        }

        guard evaluated > 0 else { return nil }
        let n = Double(evaluated)
        return BacktestResult(gamesEvaluated: evaluated,
                              accuracy: Double(correct) / n,
                              alwaysHomeAccuracy: Double(homeWins) / n,
                              brierScore: brier / n)
    }
}
