import SwiftUI

@MainActor
final class MatchupViewModel: ObservableObject {
    @Published private(set) var sport: Sport = .basketball
    @Published private(set) var teams: [Team] = []
    @Published private(set) var games: [Game] = []
    @Published var rosters: [String: [Player]] = [:]
    @Published var homeTeamID = ""
    @Published var awayTeamID = ""
    @Published var neutralSite = false
    @Published var weights = ModelWeights() {
        didSet { rebuildModel() }
    }
    @Published private(set) var backtest: BacktestResult?
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private var state: ModelState

    private let provider: SportsDataProvider
    let usingSampleData: Bool

    init(provider: SportsDataProvider = SampleDataProvider()) {
        self.provider = provider
        self.usingSampleData = provider is SampleDataProvider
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

    func selectSport(_ newSport: Sport) {
        guard newSport != sport else { return }
        sport = newSport
        Task { await load() }
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        do {
            let dataset = try await provider.loadDataset(for: sport)
            teams = dataset.teams.sorted { $0.name < $1.name }
            games = dataset.games
            rosters = Dictionary(grouping: dataset.players, by: { $0.teamID })
                .mapValues { $0.sorted { $0.rating > $1.rating } }
            homeTeamID = teams.first?.id ?? ""
            awayTeamID = teams.dropFirst().first?.id ?? ""
            rebuildModel()
        } catch {
            errorMessage = "Couldn't load data: \(error.localizedDescription)"
        }
        isLoading = false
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
