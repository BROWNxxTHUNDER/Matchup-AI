import Foundation

/// Win estimate for a single fight from career records alone.
///
/// Each record becomes a win rate pulled toward 50% (as if the fighter had six extra
/// fights split evenly), so a 5-0 prospect isn't rated like a 25-2 veteran. The two
/// strengths are compared on the log-odds scale. This ignores opponent quality, style,
/// reach, age, recent form and injuries, so treat it as a rough starting point.
enum FightModel {
    struct Result {
        let probabilityA: Double
        /// True when either fighter has fewer than 6 recorded fights.
        let limitedData: Bool

        var probabilityB: Double { 1 - probabilityA }
    }

    static let priorFights = 6.0
    static let maxConfidence = 0.9

    static func strength(_ fighter: Fighter) -> Double? {
        guard let wins = fighter.wins, let losses = fighter.losses else { return nil }
        let draws = fighter.draws ?? 0
        let total = Double(wins + losses + draws)
        let rate = (Double(wins) + 0.5 * Double(draws) + priorFights / 2) / (total + priorFights)
        return log(rate / (1 - rate))
    }

    static func predict(_ a: Fighter, _ b: Fighter) -> Result? {
        guard let strengthA = strength(a), let strengthB = strength(b) else { return nil }
        let raw = 1 / (1 + exp(-(strengthA - strengthB)))
        let clamped = min(max(raw, 1 - maxConfidence), maxConfidence)
        return Result(probabilityA: clamped, limitedData: a.fights < 6 || b.fights < 6)
    }
}
