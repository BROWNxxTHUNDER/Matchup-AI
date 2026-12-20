import SwiftUI

struct LiveFeedView: View {
    @StateObject private var vm = LiveFeedViewModel()
    @State private var selected: FeedItem?
    @State private var showLab = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    content
                    footer
                }
                .padding()
            }
            .navigationTitle("Games Now")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showLab = true } label: { Image(systemName: "slider.horizontal.3") }
                        .accessibilityLabel("Matchup lab")
                }
            }
            .refreshable { await vm.refresh(full: true) }
            .task {
                await vm.refresh(full: true)
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 60_000_000_000)
                    await vm.refresh()
                }
            }
            .sheet(item: $selected) { item in
                GameDetailSheet(item: item)
            }
            .sheet(isPresented: $showLab) {
                ContentView()
            }
        }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if vm.isLoading && vm.items.isEmpty {
            ProgressView("Finding games…")
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
        } else if vm.items.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "moon.zzz").font(.largeTitle).foregroundStyle(.secondary)
                Text(vm.errorMessage ?? "No games on right now across the NBA, NFL, NHL, MLB, Premier League or MLS.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Text("Pull down to refresh.").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
        } else {
            if let error = vm.errorMessage {
                Text(error).font(.footnote).foregroundStyle(.orange)
            }
            let live = vm.items.filter { $0.game.isLive }
            let later = vm.items.filter { !$0.game.isLive }
            if !live.isEmpty { section("Live now", items: live) }
            if !later.isEmpty { section("Later today", items: later) }
        }
    }

    private func section(_ title: String, items: [FeedItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title3.weight(.bold))
            ForEach(items) { item in
                Button { selected = item } label: { GameCard(item: item) }
                    .buttonStyle(.plain)
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let updated = vm.lastUpdated {
                (Text("Updated ") + Text(updated, style: .time))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("Picks are estimates from past results and injury reports, not guarantees. Sportsbook lines already reflect this information, so compare before you bet.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
    }
}

// MARK: - Game card

struct GameCard: View {
    let item: FeedItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            teamLine(item.away, score: item.game.awayScore)
            teamLine(item.home, score: item.game.homeScore)
            Divider()
            pick
            if let line = item.game.marketLine {
                Label("Market: \(line)", systemImage: "dollarsign.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            conditions
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var header: some View {
        HStack {
            Text(item.league.displayName)
                .font(.caption.weight(.bold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.accentColor.opacity(0.15))
                .clipShape(Capsule())
            Spacer()
            if item.game.isLive {
                Label("LIVE", systemImage: "circle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.red)
                Text(item.game.statusText).font(.caption).foregroundStyle(.secondary)
            } else {
                Text(item.game.date, style: .time).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func teamLine(_ team: Team, score: Int?) -> some View {
        HStack {
            Text(team.name).font(.headline)
            Spacer()
            if let score {
                Text("\(score)").font(.title3.weight(.bold)).monospacedDigit()
            }
        }
    }

    @ViewBuilder
    private var pick: some View {
        if let prediction = item.prediction {
            let homeFavored = prediction.homeWinProbability >= 0.5
            let favorite = homeFavored ? item.home : item.away
            let chance = Int((max(prediction.homeWinProbability, prediction.awayWinProbability) * 100).rounded())
            if chance < 55 {
                Label("Toss-up (\(chance)% / \(100 - chance)%)", systemImage: "scalemass")
                    .font(.subheadline.weight(.semibold))
            } else {
                Label("Pick: \(favorite.name) · \(chance)%", systemImage: "target")
                    .font(.subheadline.weight(.semibold))
            }
            if item.game.isLive {
                Text("Pre-game estimate; it doesn't update with the live score.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        } else {
            Text("Not enough stats loaded for a pick yet.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var conditions: some View {
        if !item.injuriesKnown {
            Text("Injury report unavailable.").font(.caption).foregroundStyle(.secondary)
        } else if item.homeInjured.isEmpty && item.awayInjured.isEmpty {
            Text("No injuries reported for either team.").font(.caption).foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                conditionLine(item.away, players: item.awayInjured)
                conditionLine(item.home, players: item.homeInjured)
            }
        }
    }

    @ViewBuilder
    private func conditionLine(_ team: Team, players: [Player]) -> some View {
        if !players.isEmpty {
            let shown = players.prefix(3).map { "\($0.name) (\($0.injuryNote ?? "out"))" }
            let extra = players.count > 3 ? " +\(players.count - 3) more" : ""
            Label("\(team.abbreviation): \(shown.joined(separator: ", "))\(extra)", systemImage: "cross.case")
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }
}

// MARK: - Detail

struct GameDetailSheet: View {
    let item: FeedItem
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let prediction = item.prediction {
                        PredictionResultView(prediction: prediction,
                                             home: item.home,
                                             away: item.away,
                                             sport: item.league.sport)
                    } else {
                        Text("Not enough stats loaded for this matchup yet.")
                            .foregroundStyle(.secondary)
                    }
                    injuryList(item.away, players: item.awayInjured)
                    injuryList(item.home, players: item.homeInjured)
                }
                .padding()
            }
            .navigationTitle("\(item.away.abbreviation) @ \(item.home.abbreviation)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private func injuryList(_ team: Team, players: [Player]) -> some View {
        if !players.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(team.name) injury report").font(.subheadline.weight(.semibold))
                ForEach(players) { player in
                    HStack {
                        Text(player.name)
                        Text(player.position).foregroundStyle(.secondary)
                        Spacer()
                        Text(player.injuryNote ?? "Out").foregroundStyle(.orange)
                    }
                    .font(.footnote)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondary.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }
}
