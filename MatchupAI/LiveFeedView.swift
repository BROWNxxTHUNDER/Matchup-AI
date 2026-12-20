import SwiftUI

enum FeedFilter: Hashable {
    case sport(Sport)
    case fighting
}

struct LiveFeedView: View {
    @StateObject private var vm = LiveFeedViewModel()
    @State private var selected: FeedItem?
    @State private var showLab = false
    @State private var filter: FeedFilter?

    // MARK: Derived

    private var sportsPresent: [Sport] {
        Sport.allCases.filter { sport in vm.items.contains { $0.league.sport == sport } }
    }

    private var hasFighting: Bool { !vm.bouts.isEmpty }

    private var availableFilters: [FeedFilter] {
        sportsPresent.map { FeedFilter.sport($0) } + (hasFighting ? [FeedFilter.fighting] : [])
    }

    /// Ignore a filter whose games have gone away.
    private var activeFilter: FeedFilter? {
        guard let filter, availableFilters.contains(filter) else { return nil }
        return filter
    }

    private var visibleSports: [Sport] {
        switch activeFilter {
        case .none: return sportsPresent
        case .some(.sport(let sport)): return [sport]
        case .some(.fighting): return []
        }
    }

    private var showFighting: Bool {
        hasFighting && (activeFilter == nil || activeFilter == .fighting)
    }

    private var totalCount: Int { vm.items.count + vm.bouts.count }

    private var liveCount: Int {
        vm.items.filter { $0.game.isLive }.count + vm.bouts.filter { $0.isLive }.count
    }

    // MARK: Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if totalCount > 0 {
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
            Text("\(totalCount) on the schedule")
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
                              count: totalCount,
                              color: .accentColor,
                              selected: activeFilter == nil)
                }
                ForEach(sportsPresent) { sport in
                    Button { filter = .sport(sport) } label: {
                        SportChip(title: sport.displayName,
                                  symbol: sport.symbol,
                                  count: vm.items.filter { $0.league.sport == sport }.count,
                                  color: sport.accent,
                                  selected: activeFilter == .sport(sport))
                    }
                }
                if hasFighting {
                    Button { filter = .fighting } label: {
                        SportChip(title: "MMA",
                                  symbol: "figure.martial.arts",
                                  count: vm.bouts.count,
                                  color: .fightAccent,
                                  selected: activeFilter == .fighting)
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.vertical, 2)
        }
    }

    @ViewBuilder
    private var content: some View {
        if vm.isLoading && totalCount == 0 {
            VStack(spacing: 12) {
                ProgressView()
                Text("Finding games…").font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 80)
        } else if totalCount == 0 {
            VStack(spacing: 10) {
                Image(systemName: "moon.zzz.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.secondary)
                Text(vm.errorMessage ?? "No games or fights on right now")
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
            if showFighting {
                FightingSection(bouts: vm.bouts)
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
            Text("Picks are estimates from past results, records and injury reports, not guarantees. Sportsbook lines already reflect this information, so compare before you bet.")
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


// MARK: - Fighting (MMA)

struct FightingSection: View {
    let bouts: [Bout]

    private var events: [String] {
        var seen: [String] = []
        for bout in bouts where !seen.contains(bout.eventName) { seen.append(bout.eventName) }
        return seen
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "figure.martial.arts")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 34, height: 34)
                    .background(Color.fightAccent)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text("MMA")
                    .font(.title2.weight(.bold))
                Spacer()
                if bouts.contains(where: { $0.isLive }) { LiveBadge() }
                Text("\(bouts.count)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            ForEach(events, id: \.self) { event in
                VStack(alignment: .leading, spacing: 10) {
                    Text(event.uppercased())
                        .font(.caption.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                    ForEach(bouts.filter { $0.eventName == event }) { bout in
                        BoutCard(bout: bout)
                    }
                }
            }
        }
    }
}

struct BoutCard: View {
    let bout: Bout

    private var accent: Color { .fightAccent }

    private var prediction: FightModel.Result? {
        bout.isFinished ? nil : FightModel.predict(bout.fighterA, bout.fighterB)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            VStack(spacing: 10) {
                fighterRow(bout.fighterA, probability: prediction?.probabilityA)
                fighterRow(bout.fighterB, probability: prediction?.probabilityB)
            }
            pick
            Divider()
            notes
        }
        .cardStyle(highlight: bout.isLive ? Color.red : nil)
    }

    private var header: some View {
        HStack {
            Text([bout.promotion, bout.weightClass].compactMap { $0 }.joined(separator: " · "))
                .font(.caption.weight(.bold))
                .foregroundStyle(accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(accent.opacity(0.16))
                .clipShape(Capsule())
            if let rounds = bout.scheduledRounds {
                Text("\(rounds) rds").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if bout.isLive {
                LiveBadge()
                if !bout.statusText.isEmpty {
                    Text(bout.statusText).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
            } else if bout.isFinished {
                Text("Final").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            } else {
                Text(bout.date, format: .dateTime.weekday(.abbreviated).hour().minute())
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func fighterRow(_ fighter: Fighter, probability: Double?) -> some View {
        HStack(spacing: 12) {
            TeamBadge(abbreviation: fighter.initials,
                      logoURL: fighter.headshot,
                      colorHex: nil,
                      fallback: accent,
                      size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(fighter.name).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                if let record = fighter.record {
                    Text(record).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            Spacer()
            if bout.isFinished && fighter.isWinner {
                Label("Won", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.green)
            }
        }
    }

    @ViewBuilder
    private var pick: some View {
        if let prediction {
            let favoriteIsA = prediction.probabilityA >= 0.5
            let favorite = favoriteIsA ? bout.fighterA : bout.fighterB
            let chance = Int((max(prediction.probabilityA, prediction.probabilityB) * 100).rounded())
            VStack(alignment: .leading, spacing: 8) {
                SplitBar(leftLabel: bout.fighterA.lastName,
                         rightLabel: bout.fighterB.lastName,
                         leftProbability: prediction.probabilityA,
                         accent: accent)
                HStack(spacing: 6) {
                    Image(systemName: chance < 55 ? "scalemass.fill" : "target").foregroundStyle(accent)
                    Text(chance < 55 ? "Toss-up" : "Model pick: \(favorite.name)")
                }
                .font(.subheadline.weight(.semibold))
            }
        } else if !bout.isFinished {
            Label("No records available for a pick", systemImage: "chart.bar")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let line = bout.marketLine {
                Label(line, systemImage: "dollarsign.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            if !bout.isFinished {
                Label(prediction?.limitedData == true
                      ? "Pick uses career records only, and one fighter has few fights on record."
                      : "Pick uses career records only. Style, reach, recent form and injuries aren't included.",
                      systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
