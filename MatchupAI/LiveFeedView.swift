import SwiftUI

struct LiveFeedView: View {
    @StateObject private var vm = LiveFeedViewModel()
    @State private var selected: FeedItem?
    @State private var showLab = false
    @State private var filter: Sport?

    // MARK: Derived

    private var sportsPresent: [Sport] {
        Sport.allCases.filter { sport in vm.items.contains { $0.league.sport == sport } }
    }

    /// Ignore a filter whose sport has no games anymore.
    private var activeFilter: Sport? {
        guard let filter, sportsPresent.contains(filter) else { return nil }
        return filter
    }

    private var visibleSports: [Sport] {
        activeFilter.map { [$0] } ?? sportsPresent
    }

    private var liveCount: Int { vm.items.filter { $0.game.isLive }.count }

    // MARK: Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !vm.items.isEmpty {
                        summary
                        filterBar
                    }
                    content
                    footer
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Color.pageBackground.ignoresSafeArea())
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

    // MARK: Pieces

    private var summary: some View {
        HStack(spacing: 8) {
            if liveCount > 0 {
                LiveBadge()
                Text("\(liveCount) in progress")
                    .font(.subheadline.weight(.semibold))
                Text("·").foregroundStyle(.secondary)
            }
            Text("\(vm.items.count) games today")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button { filter = nil } label: {
                    SportChip(title: "All",
                              symbol: "square.grid.2x2.fill",
                              count: vm.items.count,
                              color: .accentColor,
                              selected: activeFilter == nil)
                }
                ForEach(sportsPresent) { sport in
                    Button { filter = sport } label: {
                        SportChip(title: sport.displayName,
                                  symbol: sport.symbol,
                                  count: vm.items.filter { $0.league.sport == sport }.count,
                                  color: sport.accent,
                                  selected: activeFilter == sport)
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.vertical, 2)
        }
    }

    @ViewBuilder
    private var content: some View {
        if vm.isLoading && vm.items.isEmpty {
            VStack(spacing: 12) {
                ProgressView()
                Text("Finding games…").font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 80)
        } else if vm.items.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "moon.zzz.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.secondary)
                Text(vm.errorMessage ?? "No games on right now")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text("Pull down to refresh.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 80)
        } else {
            if let error = vm.errorMessage {
                Label(error, systemImage: "wifi.exclamationmark")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            ForEach(visibleSports) { sport in
                SportSection(sport: sport,
                             items: vm.items.filter { $0.league.sport == sport },
                             onSelect: { selected = $0 })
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
    }
}

// MARK: - Sport section

struct SportSection: View {
    let sport: Sport
    let items: [FeedItem]
    let onSelect: (FeedItem) -> Void

    private var leagues: [League] {
        League.allCases.filter { league in
            league.sport == sport && items.contains { $0.league == league }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            ForEach(leagues) { league in
                let leagueItems = items.filter { $0.league == league }
                VStack(alignment: .leading, spacing: 10) {
                    if leagues.count > 1 {
                        Text(league.displayName.uppercased())
                            .font(.caption.weight(.bold))
                            .tracking(0.8)
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }
                    ForEach(leagueItems) { item in
                        Button { onSelect(item) } label: { GameCard(item: item) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: sport.symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color.white)
                .frame(width: 34, height: 34)
                .background(sport.accent)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(sport.displayName)
                .font(.title2.weight(.bold))
            Spacer()
            if items.contains(where: { $0.game.isLive }) {
                LiveBadge()
            }
            Text("\(items.count)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Game card

struct GameCard: View {
    let item: FeedItem

    private var accent: Color { item.league.sport.accent }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            VStack(spacing: 10) {
                teamRow(name: item.away.name,
                        abbreviation: item.away.abbreviation,
                        logo: item.game.awayLogo,
                        color: item.game.awayColor,
                        score: item.game.awayScore)
                teamRow(name: item.home.name,
                        abbreviation: item.home.abbreviation,
                        logo: item.game.homeLogo,
                        color: item.game.homeColor,
                        score: item.game.homeScore)
            }
            pick
            Divider()
            details
        }
        .cardStyle(highlight: item.game.isLive ? Color.red : nil)
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Text(item.league.displayName)
                .font(.caption.weight(.bold))
                .foregroundStyle(accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(accent.opacity(0.14))
                .clipShape(Capsule())
            Spacer()
            if item.game.isLive {
                LiveBadge()
                if !item.game.statusText.isEmpty {
                    Text(item.game.statusText)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(item.game.date, style: .time)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func teamRow(name: String, abbreviation: String, logo: String?, color: String?, score: Int?) -> some View {
        HStack(spacing: 12) {
            TeamBadge(abbreviation: abbreviation, logoURL: logo, colorHex: color, fallback: accent, size: 40)
            Text(name)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer()
            if let score {
                Text("\(score)")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
        }
    }

    // MARK: Pick

    @ViewBuilder
    private var pick: some View {
        if let prediction = item.prediction {
            let home = prediction.homeWinProbability
            let away = prediction.awayWinProbability
            let homeFavored = home >= 0.5
            let chance = Int((max(home, away) * 100).rounded())
            let favorite = homeFavored ? item.home : item.away

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("\(item.away.abbreviation) \(Int((away * 100).rounded()))%")
                    Spacer()
                    Text("\(Int((home * 100).rounded()))% \(item.home.abbreviation)")
                }
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)

                GeometryReader { geo in
                    HStack(spacing: 3) {
                        Capsule()
                            .fill(homeFavored ? Color.gray.opacity(0.35) : accent)
                            .frame(width: max(geo.size.width * away - 1.5, 6))
                        Capsule()
                            .fill(homeFavored ? accent : Color.gray.opacity(0.35))
                    }
                }
                .frame(height: 8)

                HStack(spacing: 6) {
                    Image(systemName: chance < 55 ? "scalemass.fill" : "target")
                        .foregroundStyle(accent)
                    if chance < 55 {
                        Text("Toss-up")
                    } else {
                        Text("Model pick: \(favorite.name)")
                    }
                }
                .font(.subheadline.weight(.semibold))

                if item.game.isLive {
                    Text("Pre-game estimate. It doesn't update with the live score.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            Label("Not enough stats loaded for a pick yet", systemImage: "chart.bar")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Market and conditions

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let line = item.game.marketLine {
                Label(line, systemImage: "dollarsign.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            conditions
        }
    }

    @ViewBuilder
    private var conditions: some View {
        if !item.injuriesKnown {
            Label("Injury report unavailable", systemImage: "cross.case")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if item.homeInjured.isEmpty && item.awayInjured.isEmpty {
            Label("No injuries reported", systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(Color.green)
        } else {
            conditionLine(item.away, players: item.awayInjured)
            conditionLine(item.home, players: item.homeInjured)
        }
    }

    @ViewBuilder
    private func conditionLine(_ team: Team, players: [Player]) -> some View {
        if !players.isEmpty {
            let shown = players.prefix(3).map { "\($0.name) (\($0.injuryNote ?? "out"))" }
            let extra = players.count > 3 ? " +\(players.count - 3) more" : ""
            Label("\(team.abbreviation): \(shown.joined(separator: ", "))\(extra)", systemImage: "cross.case.fill")
                .font(.caption)
                .foregroundStyle(Color.orange)
        }
    }
}

// MARK: - Detail

struct GameDetailSheet: View {
    let item: FeedItem
    @Environment(\.dismiss) private var dismiss

    private var accent: Color { item.league.sport.accent }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    banner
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
                .padding(16)
            }
            .background(Color.pageBackground.ignoresSafeArea())
            .navigationTitle(item.league.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var banner: some View {
        HStack {
            VStack(spacing: 6) {
                TeamBadge(abbreviation: item.away.abbreviation, logoURL: item.game.awayLogo,
                          colorHex: item.game.awayColor, fallback: accent, size: 56)
                Text(item.away.name).font(.footnote.weight(.semibold)).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: 4) {
                if item.game.isLive, let a = item.game.awayScore, let h = item.game.homeScore {
                    Text("\(a) – \(h)")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    LiveBadge()
                } else {
                    Text("at").font(.subheadline).foregroundStyle(.secondary)
                    Text(item.game.date, style: .time).font(.caption).foregroundStyle(.secondary)
                }
            }
            VStack(spacing: 6) {
                TeamBadge(abbreviation: item.home.abbreviation, logoURL: item.game.homeLogo,
                          colorHex: item.game.homeColor, fallback: accent, size: 56)
                Text(item.home.name).font(.footnote.weight(.semibold)).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
        .cardStyle()
    }

    @ViewBuilder
    private func injuryList(_ team: Team, players: [Player]) -> some View {
        if !players.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("\(team.name) injury report", systemImage: "cross.case.fill")
                    .font(.subheadline.weight(.semibold))
                ForEach(players) { player in
                    HStack {
                        Text(player.name)
                        Text(player.position).foregroundStyle(.secondary)
                        Spacer()
                        Text(player.injuryNote ?? "Out").foregroundStyle(Color.orange)
                    }
                    .font(.footnote)
                }
            }
            .cardStyle()
        }
    }
}
