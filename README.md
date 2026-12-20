# Matchup AI

An iOS app (SwiftUI, iOS 16+, Xcode 15+) that estimates who wins a game in basketball, football, soccer, hockey or baseball, and shows *why*.

It ships with **fictional sample teams** so it runs immediately. Swap in real data by implementing one protocol (see below).

## What the app shows

The home screen (**Games Now**) lists every game in progress or still to play today across the NBA, WNBA, NFL, MLB, NHL, Premier League, La Liga, Bundesliga, Serie A, Ligue 1, MLS and the Champions League, plus UFC fight cards (MMA), grouped by sport with filter chips at the top. MMA picks come from career records only; the app has no boxing source yet because ESPN's public feed doesn't appear to cover it. Each card shows the live score, the model's pick, the sportsbook line when ESPN has one, and the injury report for both teams. It refreshes every minute; pull down to force a full reload. The sliders button opens the **Matchup lab** for picking any two teams, editing player ratings and tuning the model.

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

## Real data

The app loads real teams, finished games and rosters from ESPN's public, unofficial API (no key needed) for the leagues above. In the Matchup lab, pick a league at the top of the screen.

- **Games and teams** are real and drive the Elo, form and head-to-head signals.
- **Injuries** are real: players ESPN lists as "Out" are marked unavailable.
- **Player ratings are not provided by ESPN's roster feed**, so every player starts at a neutral 60. Open the roster editor (people icon) to set ratings for the stars; until you do, the player signal only reflects who is out, not how good they are.
- If the network call fails or a league is in its off-season, the app offers a **sample data** mode with fictional teams.
- The API is unofficial and can change without notice. To use a different source, implement `SportsDataProvider` (see `DataProvider.swift`) and pass it to `MatchupViewModel(provider:)`.

## Tuning ideas

- Per-sport constants (K-factor, home advantage, Elo per point) live in `Models.swift`.
- Elo isn't reset or regressed between seasons; add a regression toward 1500 if you load multiple seasons.
- Form doesn't adjust for opponent strength, and soccer draws are scored as half a win.
- Predictions are statistical estimates, not guarantees.
