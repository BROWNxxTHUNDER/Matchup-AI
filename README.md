# Matchup AI

An iOS app (SwiftUI, iOS 16+, Xcode 15+) that estimates who wins a game in basketball, football, soccer, hockey or baseball, and shows *why*.

It ships with **fictional sample teams** so it runs immediately. Swap in real data by implementing one protocol (see below).

## Run it

**Option A: XcodeGen (fastest)**
1. `brew install xcodegen`
2. In this folder run `xcodegen generate`
3. Open `MatchupAI.xcodeproj`, pick a simulator, press Run.

**Option B: by hand**
1. Xcode > File > New > Project > iOS App (Interface: SwiftUI, Language: Swift), name it `MatchupAI`.
2. Delete the template `ContentView.swift` and `MatchupAIApp.swift`.
3. Drag every file from the `MatchupAI/` folder into the project (tick "Copy items if needed").
4. Add a Unit Testing Bundle target and drag in `MatchupAITests/PredictionEngineTests.swift`.

Note: this code was written without access to a Swift compiler, so expect to fix the odd compile error on first build.

## How the prediction works

Each signal is converted into "Elo points of advantage for the home team", then blended with adjustable weights:

| Signal | What it measures |
|---|---|
| Team rating (Elo) | Ratings learned from every past result, scaled by margin of victory |
| Recent form | Recency-weighted average margin over the last 10 games |
| Player strength | Weighted average of the best *available* players (injuries count) |
| Head-to-head | Last 8 meetings, pulled toward 50/50 when there are few |

Home advantage is added after blending. Win probability is `1 / (1 + 10^(-diff/400))`. Projected score blends each team's offense with the opponent's defense, shifted to match the projected margin.

In the app:
- **Rosters** (people icon): toggle players out or edit ratings and the prediction updates live.
- **Model** (sliders icon): change signal weights and see a back-test, replaying the season and checking whether the model beats "always pick the home team".

## Plugging in real data

Implement `SportsDataProvider` in `DataProvider.swift`:

```swift
struct MyProvider: SportsDataProvider {
    func loadDataset(for sport: Sport) async throws -> SportDataset {
        // fetch from your API/CSV, then return teams, games and players
    }
}
```

then change `MatchupViewModel(provider: MyProvider())`. You need:
- **Games**: date, home team, away team, final scores
- **Players** (optional): a 0-99 rating per player, plus availability. Map any stat you like (PER, WAR, EPA, etc.) onto that scale.

Free and paid sports APIs exist for most leagues; check each one's terms and rate limits before relying on it.

## Tuning ideas

- Per-sport constants (K-factor, home advantage, Elo per point) live in `Models.swift`.
- Elo isn't reset or regressed between seasons; add a regression toward 1500 if you load multiple seasons.
- Form doesn't adjust for opponent strength, and soccer draws are scored as half a win.
- Predictions are statistical estimates, not guarantees.
