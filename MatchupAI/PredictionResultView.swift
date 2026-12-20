import SwiftUI

private let homeColor = Color.blue
private let awayColor = Color.orange

struct PredictionResultView: View {
    let prediction: Prediction
    let home: Team
    let away: Team
    let sport: Sport

    private var favorite: Team { prediction.homeWinProbability >= 0.5 ? home : away }
    private var favoriteProbability: Double { max(prediction.homeWinProbability, prediction.awayWinProbability) }

    private var factorScale: Double {
        let biggest = prediction.factors.map { abs($0.homeEdge) }.max() ?? 0
        return max(biggest, 100 / sport.eloPerMarginPoint)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headline
            probabilityCard
            scoreCard
            factorsCard
            notesCard
            Text("Estimates come from past results and the ratings you provide. They are not guarantees, and not betting advice.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Sections

    private var headline: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(favorite.name) favored")
                .font(.title2.weight(.bold))
            Text("\(percent(favoriteProbability)) chance to win")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text(prediction.dataQuality.label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var probabilityCard: some View {
        card {
            HStack {
                VStack(alignment: .leading) {
                    Text(away.abbreviation).font(.caption).foregroundStyle(awayColor)
                    Text(percent(prediction.awayWinProbability)).font(.title3.weight(.semibold))
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text(home.abbreviation).font(.caption).foregroundStyle(homeColor)
                    Text(percent(prediction.homeWinProbability)).font(.title3.weight(.semibold))
                }
            }
            ProbabilityBar(homeProbability: prediction.homeWinProbability)
        }
    }

    private var scoreCard: some View {
        card {
            Text("Projected score").font(.subheadline.weight(.semibold))
            HStack {
                scoreColumn(team: away, score: prediction.projectedAwayScore, color: awayColor)
                Spacer()
                Text("at").foregroundStyle(.secondary)
                Spacer()
                scoreColumn(team: home, score: prediction.projectedHomeScore, color: homeColor)
            }
        }
    }

    private func scoreColumn(team: Team, score: Double, color: Color) -> some View {
        VStack {
            Text(team.abbreviation).font(.caption).foregroundStyle(color)
            Text(sport.lowScoring ? String(format: "%.1f", score) : String(Int(score.rounded())))
                .font(.largeTitle.weight(.bold))
                .monospacedDigit()
        }
    }

    private var factorsCard: some View {
        card {
            Text("Why").font(.subheadline.weight(.semibold))
            Text("Bars show which team each signal favors, in \(sport.scoreUnit) of expected margin.")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(prediction.factors) { factor in
                FactorRow(factor: factor,
                          scale: factorScale,
                          sport: sport,
                          homeName: home.abbreviation,
                          awayName: away.abbreviation)
            }
        }
    }

    @ViewBuilder
    private var notesCard: some View {
        if !prediction.notes.isEmpty {
            card {
                ForEach(prediction.notes, id: \.self) { note in
                    Label(note, systemImage: "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Helpers

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) { content() }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondary.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func percent(_ p: Double) -> String {
        String(format: "%.0f%%", p * 100)
    }
}

// MARK: - Components

struct ProbabilityBar: View {
    let homeProbability: Double

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                Rectangle()
                    .fill(awayColor)
                    .frame(width: max(geo.size.width * (1 - homeProbability) - 1, 0))
                Rectangle()
                    .fill(homeColor)
            }
            .clipShape(Capsule())
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

struct FactorRow: View {
    let factor: PredictionFactor
    let scale: Double
    let sport: Sport
    let homeName: String
    let awayName: String

    private var favorsHome: Bool { factor.homeEdge >= 0 }
    private var barColor: Color { favorsHome ? homeColor : awayColor }

    private var edgeText: String {
        let format = sport.lowScoring ? "%.2f" : "%.1f"
        let amount = String(format: format, abs(factor.homeEdge))
        return "\(favorsHome ? homeName : awayName) +\(amount) \(sport.scoreUnit)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(factor.name, systemImage: factor.symbol)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(edgeText)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(barColor)
            }
            GeometryReader { geo in
                let half = geo.size.width / 2
                let fraction = min(abs(factor.homeEdge) / max(scale, 0.0001), 1)
                let barWidth = half * fraction
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.15))
                    Rectangle()
                        .fill(barColor)
                        .frame(width: barWidth, height: 8)
                        .offset(x: favorsHome ? half : half - barWidth)
                }
                .clipShape(Capsule())
            }
            .frame(height: 8)
            Text(factor.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
