import SwiftUI

struct ContentView: View {
    @StateObject private var vm = MatchupViewModel()
    @State private var showRosters = false
    @State private var showModel = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    sportPicker
                    if vm.usingSampleData { sampleBanner }
                    upcomingSection
                    matchupCard
                    resultSection
                }
                .padding()
            }
            .refreshable { await vm.load() }
            .navigationTitle("Matchup AI")
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button { showRosters = true } label: { Image(systemName: "person.3") }
                        .accessibilityLabel("Edit rosters and injuries")
                    Button { showModel = true } label: { Image(systemName: "slider.horizontal.3") }
                        .accessibilityLabel("Model settings")
                }
            }
            .sheet(isPresented: $showRosters) { RosterEditorView(vm: vm) }
            .sheet(isPresented: $showModel) { ModelSettingsView(vm: vm) }
            .task { await vm.load() }
        }
    }

    // MARK: Pieces

    private var sportPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(League.allCases) { league in
                    Button {
                        vm.selectLeague(league)
                    } label: {
                        Label(league.displayName, systemImage: league.sport.symbol)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(vm.league == league ? Color.accentColor : Color.secondary.opacity(0.15))
                            .foregroundColor(vm.league == league ? .white : .primary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var sampleBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Sample mode: fictional teams and made-up games.", systemImage: "info.circle")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Switch back to real data") { vm.setSampleMode(false) }
                .font(.footnote.weight(.semibold))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var upcomingSection: some View {
        if !vm.upcoming.isEmpty && !vm.isLoading {
            VStack(alignment: .leading, spacing: 8) {
                Text("Today's games").font(.headline)
                Text("Tap a game to see the full breakdown. Pull down to refresh.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(vm.upcoming) { game in
                    Button { vm.selectMatchup(game) } label: { upcomingRow(game) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func upcomingRow(_ game: UpcomingGame) -> some View {
        let home = vm.team(withID: game.homeTeamID)
        let away = vm.team(withID: game.awayTeamID)
        let prediction = vm.quickPrediction(for: game)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(away?.abbreviation ?? "?") @ \(home?.abbreviation ?? "?")")
                    .font(.headline)
                Spacer()
                if game.isLive, let h = game.homeScore, let a = game.awayScore {
                    Text("LIVE \(a)-\(h)").font(.subheadline.weight(.bold)).foregroundStyle(.red)
                } else {
                    Text(game.date, style: .time).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if let prediction, let home, let away {
                let homeFavored = prediction.homeWinProbability >= 0.5
                let favorite = homeFavored ? home : away
                let chance = max(prediction.homeWinProbability, prediction.awayWinProbability)
                Text("Model: \(favorite.name) \(Int((chance * 100).rounded()))%")
                    .font(.subheadline)
            }
            if let line = game.marketLine {
                Text("Market: \(line)").font(.caption).foregroundStyle(.secondary)
            }
            if game.isLive {
                Text("Live scores don't change the pre-game prediction.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var matchupCard: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center) {
                teamPicker(title: "Home", selection: $vm.homeTeamID)
                Button { vm.swapTeams() } label: {
                    Image(systemName: "arrow.left.arrow.right.circle.fill").font(.title2)
                }
                .accessibilityLabel("Swap home and away")
                teamPicker(title: "Away", selection: $vm.awayTeamID)
            }
            Toggle("Neutral site (no home advantage)", isOn: $vm.neutralSite)
                .font(.subheadline)
        }
        .padding()
        .background(Color.secondary.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func teamPicker(title: String, selection: Binding<String>) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Picker(title, selection: selection) {
                ForEach(vm.teams) { team in
                    Text(team.name).tag(team.id)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var resultSection: some View {
        if vm.isLoading {
            ProgressView("Loading \(vm.league.displayName) games…").padding()
        } else if let error = vm.errorMessage {
            VStack(spacing: 10) {
                Text("Couldn't load \(vm.league.displayName) data").font(.headline)
                Text(error).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Try again") { Task { await vm.load() } }
                    .buttonStyle(.borderedProminent)
                Button("Use sample data instead") { vm.setSampleMode(true) }
            }
            .padding()
        } else if let prediction = vm.prediction,
                  let home = vm.team(withID: prediction.homeTeamID),
                  let away = vm.team(withID: prediction.awayTeamID) {
            PredictionResultView(prediction: prediction, home: home, away: away, sport: vm.sport)
        } else {
            Text("Pick two different teams to see a prediction.")
                .foregroundStyle(.secondary)
                .padding()
        }
    }
}
