import SwiftUI

@MainActor
final class MatchupViewModel: ObservableObject {
    @Published private(set) var league: League = .nba
    @Published private(set) var teams: [Team] = []
    @Published private(set) var games: [Game] = []
    @Published var rosters: [String: [Player]] = [:]
    @Published var homeTeamID = ""
    @Published var awayTeamID = ""
    @Published var neutralSite = false
    @Published var weights = ModelWeights() {
        didSet { rebuildModel() }
    }
    @Published private(set) var upcoming: [UpcomingGame] = []
    @Published private(set) var backtest: BacktestResult?
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var usingSampleData = false
    @Published private var state: ModelState

    private let liveProvider: SportsDataProvider
    private let sampleProvider: SportsDataProvider = SampleDataProvider()

    var sport: Sport { league.sport }

    init(provider: SportsDataProvider = ESPNProvider()) {
        self.liveProvider = provider
        self.state = ModelState(sport: .basketball)
    }

    // MARK: Derived

    func team(withID id: String) -> Team? {
        teams.first { $0.id == id }
    }

    /// Recomputed whenever any input changes, so toggling an injury updates instantly.
    var prediction: Prediction? {
        guard !homeTeamID.isEmpty, !awayTeamID.isEmpty, homeTeamID != awayTeamID else { return nil }
        return state.predict(homeID: homeTeamID,
                             awayID: awayTeamID,
                             homePlayers: rosters[homeTeamID] ?? [],
                             awayPlayers: rosters[awayTeamID] ?? [],
                             neutralSite: neutralSite)
    }

    // MARK: Actions

    func selectLeague(_ newLeague: League) {
        guard newLeague != league else { return }
        league = newLeague
        Task { await load() }
    }

    func setSampleMode(_ enabled: Bool) {
        usingSampleData = enabled
        Task { await load() }
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        let provider = usingSampleData ? sampleProvider : liveProvider
        let requested = league
        do {
            let dataset = try await provider.loadDataset(for: requested)
            guard requested == league else { return } // user switched leagues mid-load
            teams = dataset.teams.sorted { $0.name < $1.name }
            games = dataset.games
            rosters = Dictionary(grouping: dataset.players, by: { $0.teamID })
                .mapValues { $0.sorted { $0.rating > $1.rating } }
            homeTeamID = teams.first?.id ?? ""
            awayTeamID = teams.dropFirst().first?.id ?? ""
            rebuildModel()
            let teamIDs = Set(teams.map { $0.id })
            let slate = (try? await provider.loadUpcoming(for: requested)) ?? []
            if requested == league {
                upcoming = slate.filter { teamIDs.contains($0.homeTeamID) && teamIDs.contains($0.awayTeamID) }
            }
        } catch {
            guard requested == league else { return }
            teams = []
            games = []
            upcoming = []
            rosters = [:]
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    /// Prediction for any listed game, using the same model and current roster edits.
    func quickPrediction(for game: UpcomingGame) -> Prediction? {
        state.predict(homeID: game.homeTeamID,
                      awayID: game.awayTeamID,
                      homePlayers: rosters[game.homeTeamID] ?? [],
                      awayPlayers: rosters[game.awayTeamID] ?? [],
                      neutralSite: false)
    }

    func selectMatchup(_ game: UpcomingGame) {
        homeTeamID = game.homeTeamID
        awayTeamID = game.awayTeamID
        neutralSite = false
    }

    func swapTeams() {
        let oldHome = homeTeamID
        homeTeamID = awayTeamID
        awayTeamID = oldHome
    }

    func setAvailability(_ player: Player, _ available: Bool) {
        guard var list = rosters[player.teamID],
              let index = list.firstIndex(where: { $0.id == player.id }) else { return }
        list[index].isAvailable = available
        rosters[player.teamID] = list
    }

    func setRating(_ player: Player, _ rating: Int) {
        guard var list = rosters[player.teamID],
              let index = list.firstIndex(where: { $0.id == player.id }) else { return }
        list[index].rating = rating
        rosters[player.teamID] = list
    }

    func resetWeights() {
        weights = ModelWeights()
    }

    // MARK: Model

    private func rebuildModel() {
        let ordered = games.sorted { $0.date < $1.date }
        var newState = ModelState(sport: sport, weights: weights)
        for game in ordered { newState.record(game) }
        state = newState
        backtest = Backtester.run(games: ordered, sport: sport, weights: weights)
    }
}
