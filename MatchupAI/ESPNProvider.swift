import Foundation

/// Loads real teams, finished games and rosters from ESPN's public (unofficial) API.
/// No API key needed. Because the API is unofficial, field names can change; every
/// field is read defensively so a surprise means "skipped", not "crash".
struct ESPNProvider: SportsDataProvider {
    enum ProviderError: LocalizedError {
        case badResponse
        case noTeams
        case noGames

        var errorDescription: String? {
            switch self {
            case .badResponse: return "The sports server sent something unexpected."
            case .noTeams: return "No teams were returned for this league."
            case .noGames: return "No finished games were found for this league yet (it may be the off-season)."
            }
        }
    }

    typealias JSON = [String: Any]

    var session: URLSession = .shared

    func loadDataset(for league: League) async throws -> SportDataset {
        let base = "https://site.api.espn.com/apis/site/v2/sports/\(league.espnPath)"
        let teamsJSON = try await fetch("\(base)/teams")
        let teams = Self.parseTeams(teamsJSON, sport: league.sport)
        guard !teams.isEmpty else { throw ProviderError.noTeams }

        // Fetch every team's schedule and roster at the same time.
        var allGames: [String: Game] = [:]
        var players: [Player] = []
        let session = self.session

        await withTaskGroup(of: ([Game], [Player]).self) { group in
            for team in teams {
                group.addTask {
                    let scheduleJSON = try? await Self.fetch("\(base)/teams/\(team.id)/schedule", session: session)
                    let rosterJSON = try? await Self.fetch("\(base)/teams/\(team.id)/roster", session: session)
                    let games = scheduleJSON.map { Self.parseGames($0) } ?? []
                    let roster = rosterJSON.map { Self.parseRoster($0, teamID: team.id) } ?? []
                    return (games, roster)
                }
            }
            for await (games, roster) in group {
                for game in games { allGames[game.id] = game }
                players.append(contentsOf: roster)
            }
        }

        // Keep only games between two teams in this league.
        let teamIDs = Set(teams.map { $0.id })
        let games = allGames.values
            .filter { teamIDs.contains($0.homeTeamID) && teamIDs.contains($0.awayTeamID) }
            .sorted { $0.date < $1.date }
        guard !games.isEmpty else { throw ProviderError.noGames }

        return SportDataset(teams: teams, games: games, players: players)
    }

    /// Today's slate (or the current week for the NFL): scheduled and in-progress games.
    func loadUpcoming(for league: League) async throws -> [UpcomingGame] {
        let json = try await fetch("https://site.api.espn.com/apis/site/v2/sports/\(league.espnPath)/scoreboard")
        return Self.parseUpcoming(json)
    }

    /// Current and upcoming UFC fight cards.
    func loadBouts() async throws -> [Bout] {
        let json = try await fetch("https://site.api.espn.com/apis/site/v2/sports/mma/ufc/scoreboard")
        return Self.parseBouts(json, promotion: "UFC")
    }

    // MARK: Networking

    private func fetch(_ urlString: String) async throws -> JSON {
        try await Self.fetch(urlString, session: session)
    }

    private static func fetch(_ urlString: String, session: URLSession) async throws -> JSON {
        guard let url = URL(string: urlString) else { throw ProviderError.badResponse }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let json = try JSONSerialization.jsonObject(with: data) as? JSON else {
            throw ProviderError.badResponse
        }
        return json
    }

    // MARK: Parsing

    static func parseTeams(_ json: JSON, sport: Sport) -> [Team] {
        guard let sports = json["sports"] as? [JSON],
              let leagues = sports.first?["leagues"] as? [JSON],
              let entries = leagues.first?["teams"] as? [JSON] else { return [] }
        return entries.compactMap { entry -> Team? in
            guard let team = entry["team"] as? JSON,
                  let id = string(team["id"]),
                  let name = (team["displayName"] as? String) ?? (team["name"] as? String) else { return nil }
            let abbreviation = (team["abbreviation"] as? String) ?? String(name.prefix(3)).uppercased()
            return Team(id: id, name: name, abbreviation: abbreviation, sport: sport)
        }
    }

    static func parseGames(_ json: JSON) -> [Game] {
        guard let events = json["events"] as? [JSON] else { return [] }
        return events.compactMap { event -> Game? in
            guard let id = string(event["id"]),
                  let dateString = event["date"] as? String,
                  let date = parseDate(dateString),
                  let competition = (event["competitions"] as? [JSON])?.first,
                  let competitors = competition["competitors"] as? [JSON] else { return nil }

            // A game only counts once it is finished.
            let status = (competition["status"] as? JSON) ?? (event["status"] as? JSON)
            let completed = ((status?["type"] as? JSON)?["completed"] as? Bool) ?? false
            guard completed else { return nil }

            var homeID: String?
            var awayID: String?
            var homeScore: Int?
            var awayScore: Int?
            for competitor in competitors {
                guard let teamID = string((competitor["team"] as? JSON)?["id"]) ?? string(competitor["id"]) else { continue }
                let score = parseScore(competitor["score"])
                switch competitor["homeAway"] as? String {
                case "home": homeID = teamID; homeScore = score
                case "away": awayID = teamID; awayScore = score
                default: break
                }
            }
            guard let h = homeID, let a = awayID, let hs = homeScore, let aS = awayScore else { return nil }

            return Game(id: id,
                        date: date,
                        homeTeamID: h,
                        awayTeamID: a,
                        homeScore: hs,
                        awayScore: aS,
                        neutralSite: (competition["neutralSite"] as? Bool) ?? false)
        }
    }

    static func parseUpcoming(_ json: JSON) -> [UpcomingGame] {
        typealias Side = (id: String, name: String, abbr: String, score: Int?, logo: String?, color: String?)
        guard let events = json["events"] as? [JSON] else { return [] }
        return events.compactMap { event -> UpcomingGame? in
            guard let id = string(event["id"]),
                  let dateString = event["date"] as? String,
                  let date = parseDate(dateString),
                  let competition = (event["competitions"] as? [JSON])?.first,
                  let competitors = competition["competitors"] as? [JSON] else { return nil }

            let status = (competition["status"] as? JSON) ?? (event["status"] as? JSON)
            let type = status?["type"] as? JSON
            let state = (type?["state"] as? String) ?? "pre"
            guard state != "post" else { return nil }

            var home: Side?
            var away: Side?
            for competitor in competitors {
                guard let team = competitor["team"] as? JSON, let teamID = string(team["id"]) else { continue }
                let name = (team["displayName"] as? String) ?? (team["name"] as? String) ?? "Team \(teamID)"
                let abbr = (team["abbreviation"] as? String) ?? String(name.prefix(3)).uppercased()
                let logo = (team["logo"] as? String) ?? ((team["logos"] as? [JSON])?.first?["href"] as? String)
                let side: Side = (id: teamID, name: name, abbr: abbr,
                                  score: parseScore(competitor["score"]),
                                  logo: logo, color: team["color"] as? String)
                switch competitor["homeAway"] as? String {
                case "home": home = side
                case "away": away = side
                default: break
                }
            }
            guard let h = home, let a = away else { return nil }

            var line: String?
            if let odds = (competition["odds"] as? [JSON])?.first {
                var parts: [String] = []
                if let details = odds["details"] as? String, !details.isEmpty { parts.append(details) }
                if let total = string(odds["overUnder"]) { parts.append("O/U \(total)") }
                if !parts.isEmpty { line = parts.joined(separator: " · ") }
            }

            let live = state == "in"
            return UpcomingGame(id: id,
                                date: date,
                                homeTeamID: h.id,
                                awayTeamID: a.id,
                                homeName: h.name,
                                awayName: a.name,
                                homeAbbr: h.abbr,
                                awayAbbr: a.abbr,
                                homeLogo: h.logo,
                                awayLogo: a.logo,
                                homeColor: h.color,
                                awayColor: a.color,
                                statusText: (type?["shortDetail"] as? String) ?? "",
                                isLive: live,
                                homeScore: live ? h.score : nil,
                                awayScore: live ? a.score : nil,
                                marketLine: line)
        }
        .sorted { $0.date < $1.date }
    }

    /// Keeps fights in the next 7 days, plus ones that finished within the last 18 hours.
    static func parseBouts(_ json: JSON, promotion: String, now: Date = Date()) -> [Bout] {
        guard let events = json["events"] as? [JSON] else { return [] }
        var result: [Bout] = []

        for event in events {
            let eventName = (event["shortName"] as? String) ?? (event["name"] as? String) ?? promotion
            guard let competitions = event["competitions"] as? [JSON] else { continue }

            for competition in competitions {
                guard let id = string(competition["id"]),
                      let competitors = competition["competitors"] as? [JSON],
                      competitors.count >= 2,
                      let date = ((competition["date"] as? String) ?? (event["date"] as? String)).flatMap({ parseDate($0) })
                else { continue }

                let status = (competition["status"] as? JSON) ?? (event["status"] as? JSON)
                let type = status?["type"] as? JSON
                let state = (type?["state"] as? String) ?? "pre"
                let finished = state == "post"
                if date > now.addingTimeInterval(7 * 86_400) { continue }
                if finished && date < now.addingTimeInterval(-18 * 3_600) { continue }

                let ordered = competitors.sorted {
                    (($0["order"] as? NSNumber)?.intValue ?? 0) < (($1["order"] as? NSNumber)?.intValue ?? 0)
                }
                guard let a = parseFighter(ordered[0]), let b = parseFighter(ordered[1]) else { continue }

                let kind = competition["type"] as? JSON
                let weightClass = (kind?["text"] as? String) ?? (kind?["abbreviation"] as? String)
                let rounds = (((competition["format"] as? JSON)?["regulation"] as? JSON)?["periods"] as? NSNumber)?.intValue

                var line: String?
                if let odds = (competition["odds"] as? [JSON])?.first,
                   let details = odds["details"] as? String, !details.isEmpty {
                    line = details
                }

                result.append(Bout(id: id,
                                   promotion: promotion,
                                   eventName: eventName,
                                   date: date,
                                   weightClass: weightClass,
                                   scheduledRounds: rounds,
                                   statusText: (type?["shortDetail"] as? String) ?? (type?["description"] as? String) ?? "",
                                   isLive: state == "in",
                                   isFinished: finished,
                                   fighterA: a,
                                   fighterB: b,
                                   marketLine: line))
            }
        }

        return result.sorted { x, y in
            if x.isLive != y.isLive { return x.isLive }
            return x.date < y.date
        }
    }

    private static func parseFighter(_ competitor: JSON) -> Fighter? {
        let athlete = competitor["athlete"] as? JSON
        guard let id = string(athlete?["id"]) ?? string(competitor["id"]) else { return nil }
        let name = (athlete?["displayName"] as? String) ?? (athlete?["fullName"] as? String) ?? "Fighter"

        var headshot = athlete?["headshot"] as? String
        if headshot == nil { headshot = (athlete?["headshot"] as? JSON)?["href"] as? String }

        var wins: Int?
        var losses: Int?
        var draws: Int?
        if let summary = (competitor["records"] as? [JSON])?.first?["summary"] as? String {
            let numbers = summary.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            if numbers.count >= 2 {
                wins = numbers[0]
                losses = numbers[1]
                draws = numbers.count >= 3 ? numbers[2] : 0
            }
        }

        return Fighter(id: id,
                       name: name,
                       wins: wins,
                       losses: losses,
                       draws: draws,
                       headshot: headshot,
                       isWinner: (competitor["winner"] as? Bool) ?? false)
    }

    /// Rosters come either as a flat list (basketball) or grouped by position (football).
    /// ESPN's roster has no quality rating, so every player starts at a neutral 60.
    /// Injury status is real: players listed as "Out" are marked unavailable.
    /// Use the roster editor to set ratings for the players who matter.
    static func parseRoster(_ json: JSON, teamID: String) -> [Player] {
        guard let athletes = json["athletes"] as? [JSON] else { return [] }
        var flat: [JSON] = []
        for entry in athletes {
            if let items = entry["items"] as? [JSON] {
                flat.append(contentsOf: items)
            } else {
                flat.append(entry)
            }
        }
        return flat.compactMap { athlete -> Player? in
            guard let id = string(athlete["id"]),
                  let name = (athlete["displayName"] as? String) ?? (athlete["fullName"] as? String) else { return nil }
            let position = ((athlete["position"] as? JSON)?["abbreviation"] as? String) ?? "-"
            let injuries = (athlete["injuries"] as? [JSON]) ?? []
            let statuses = injuries.compactMap { injury -> String? in
                (injury["status"] as? String) ?? ((injury["type"] as? JSON)?["description"] as? String)
            }
            let isOut = statuses.contains { $0.lowercased().contains("out") }
            return Player(id: "\(teamID)-\(id)",
                          teamID: teamID,
                          name: name,
                          position: position,
                          rating: 60,
                          isAvailable: !isOut,
                          injuryNote: statuses.first)
        }
    }

    // MARK: Small helpers

    private static func string(_ value: Any?) -> String? {
        if let s = value as? String { return s }
        if let n = value as? NSNumber { return n.stringValue }
        return nil
    }

    /// Scores arrive as "110", 110, or {"value": 110.0, "displayValue": "110"}.
    private static func parseScore(_ value: Any?) -> Int? {
        if let s = value as? String { return Int(s) ?? Double(s).map { Int($0) } }
        if let n = value as? NSNumber { return n.intValue }
        if let dict = value as? JSON {
            if let v = dict["value"] as? NSNumber { return v.intValue }
            if let d = dict["displayValue"] as? String { return Int(d) }
        }
        return nil
    }

    /// ESPN dates look like "2026-12-18T00:30Z" (no seconds), so try a few formats.
    private static func parseDate(_ string: String) -> Date? {
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: string) { return date }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: string) { return date }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm'Z'"
        return formatter.date(from: string)
    }
}
