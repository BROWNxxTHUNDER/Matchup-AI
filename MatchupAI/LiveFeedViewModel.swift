import SwiftUI

/// One row in the feed: a game, the model's pick, and each team's injury report.
struct FeedItem: Identifiable {
    let league: League
    let game: UpcomingGame
    let home: Team
    let away: Team
    let prediction: Prediction?
    let homeInjured: [Player]
    let awayInjured: [Player]
    /// False when rosters didn't load, so "no injuries" can't be claimed.
    let injuriesKnown: Bool

    var id: String { "\(league.rawValue)-\(game.id)" }
}

private struct LeagueModel {
    let state: ModelState
    let rosters: [String: [Player]]
    let loadedAt: Date
}

/// Builds the "what's on right now" feed across every league.
/// Cheap scoreboard calls run every refresh; the heavier history (for the model)
/// loads only for leagues that actually have games, and is reused for 30 minutes.
@MainActor
final class LiveFeedViewModel: ObservableObject {
    @Published private(set) var items: [FeedItem] = []
    @Published private(set) var bouts: [Bout] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var lastUpdated: Date?

    private let provider: SportsDataProvider
    private var models: [League: LeagueModel] = [:]
    private var slates: [League: [UpcomingGame]] = [:]
    private let staleAfter: TimeInterval = 30 * 60

    init(provider: SportsDataProvider = ESPNProvider()) {
        self.provider = provider
    }

    func refresh(full: Bool = false) async {
        if items.isEmpty { isLoading = true }
        defer { isLoading = false }
        let provider = self.provider

        // 1. Fight cards, then today's games in every league.
        let fetchedBouts = try? await provider.loadBouts()
        var fetched: [League: [UpcomingGame]] = [:]
        await withTaskGroup(of: (League, [UpcomingGame]?).self) { group in
            for league in League.allCases {
                group.addTask { (league, try? await provider.loadUpcoming(for: league)) }
            }
            for await (league, games) in group {
                if let games { fetched[league] = games }
            }
        }
        guard !fetched.isEmpty || fetchedBouts != nil else {
            errorMessage = "Couldn't reach the sports server. Check your connection, then pull down to retry."
            return
        }
        errorMessage = nil
        slates = fetched
        bouts = fetchedBouts ?? []

        // 2. Team history, only for leagues with games and only when missing or stale.
        let now = Date()
        let needed = fetched.filter { !$0.value.isEmpty }.keys.filter { league in
            guard let model = models[league] else { return true }
            return full || now.timeIntervalSince(model.loadedAt) > staleAfter
        }
        var loaded: [League: LeagueModel] = [:]
        await withTaskGroup(of: (League, SportDataset?).self) { group in
            for league in needed {
                group.addTask { (league, try? await provider.loadDataset(for: league)) }
            }
            for await (league, dataset) in group {
                if let dataset { loaded[league] = Self.buildModel(league: league, dataset: dataset) }
            }
        }
        for (league, model) in loaded { models[league] = model }

        // 3. Combine.
        items = buildItems()
        lastUpdated = Date()
    }

    private static func buildModel(league: League, dataset: SportDataset) -> LeagueModel {
        var state = ModelState(sport: league.sport)
        for game in dataset.games.sorted(by: { $0.date < $1.date }) {
            state.record(game)
        }
        return LeagueModel(state: state,
                           rosters: Dictionary(grouping: dataset.players, by: { $0.teamID }),
                           loadedAt: Date())
    }

    private func buildItems() -> [FeedItem] {
        var result: [FeedItem] = []
        for (league, games) in slates {
            let model = models[league]
            for game in games {
                let home = Team(id: game.homeTeamID, name: game.homeName, abbreviation: game.homeAbbr, sport: league.sport)
                let away = Team(id: game.awayTeamID, name: game.awayName, abbreviation: game.awayAbbr, sport: league.sport)
                let homePlayers = model?.rosters[game.homeTeamID] ?? []
                let awayPlayers = model?.rosters[game.awayTeamID] ?? []
                let prediction = model?.state.predict(homeID: game.homeTeamID,
                                                      awayID: game.awayTeamID,
                                                      homePlayers: homePlayers,
                                                      awayPlayers: awayPlayers,
                                                      neutralSite: false)
                result.append(FeedItem(league: league,
                                       game: game,
                                       home: home,
                                       away: away,
                                       prediction: prediction,
                                       homeInjured: Self.injured(homePlayers),
                                       awayInjured: Self.injured(awayPlayers),
                                       injuriesKnown: !homePlayers.isEmpty && !awayPlayers.isEmpty))
            }
        }
        return result.sorted { a, b in
            if a.game.isLive != b.game.isLive { return a.game.isLive }
            if a.game.date != b.game.date { return a.game.date < b.game.date }
            return a.id < b.id
        }
    }

    /// Players with an injury-report entry, those ruled out first.
    private static func injured(_ players: [Player]) -> [Player] {
        players
            .filter { $0.injuryNote != nil || !$0.isAvailable }
            .sorted { lhs, rhs in
                if lhs.isAvailable != rhs.isAvailable { return !lhs.isAvailable }
                return lhs.name < rhs.name
            }
    }
}
