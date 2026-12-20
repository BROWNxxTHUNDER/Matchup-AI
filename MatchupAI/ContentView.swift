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
                    matchupCard
                    resultSection
                }
                .padding()
            }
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
                ForEach(Sport.allCases) { sport in
                    Button {
                        vm.selectSport(sport)
                    } label: {
                        Label(sport.displayName, systemImage: sport.symbol)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(vm.sport == sport ? Color.accentColor : Color.secondary.opacity(0.15))
                            .foregroundColor(vm.sport == sport ? .white : .primary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var sampleBanner: some View {
        Label("Sample data: fictional teams and made-up games. Connect a real data provider for real predictions.",
              systemImage: "info.circle")
            .font(.footnote)
            .foregroundStyle(.secondary)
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
            ProgressView("Loading games…").padding()
        } else if let error = vm.errorMessage {
            Text(error).foregroundStyle(.red)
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
