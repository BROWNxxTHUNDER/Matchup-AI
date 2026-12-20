import SwiftUI

/// Lets you play "what if": mark players injured or resting, or adjust their ratings,
/// and watch the prediction update.
struct RosterEditorView: View {
    @ObservedObject var vm: MatchupViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showingHome = true

    private var teamID: String { showingHome ? vm.homeTeamID : vm.awayTeamID }

    private func name(for id: String) -> String {
        vm.team(withID: id)?.name ?? "Team"
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Team", selection: $showingHome) {
                        Text(name(for: vm.homeTeamID)).tag(true)
                        Text(name(for: vm.awayTeamID)).tag(false)
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    ForEach(vm.rosters[teamID] ?? []) { player in
                        VStack(alignment: .leading, spacing: 6) {
                            Toggle(isOn: Binding(
                                get: { player.isAvailable },
                                set: { vm.setAvailability(player, $0) }
                            )) {
                                VStack(alignment: .leading) {
                                    Text(player.name)
                                    Text("\(player.position) · \(player.isAvailable ? "available" : "out")")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Stepper("Rating: \(player.rating)", value: Binding(
                                get: { player.rating },
                                set: { vm.setRating(player, $0) }
                            ), in: 30...99)
                            .font(.subheadline)
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    Text("Players")
                } footer: {
                    Text("Switch a player off to simulate an injury or rest day. Ratings run 0 to 99; use whatever stat you trust and map it onto that scale.")
                }
            }
            .navigationTitle("Rosters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
