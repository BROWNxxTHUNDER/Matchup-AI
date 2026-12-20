import SwiftUI

/// Tune how much each signal counts, and see how well the model would have done
/// on the games already in the data set.
struct ModelSettingsView: View {
    @ObservedObject var vm: MatchupViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    weightRow("Team rating (Elo)", value: $vm.weights.elo)
                    weightRow("Recent form", value: $vm.weights.form)
                    weightRow("Player strength", value: $vm.weights.players)
                    weightRow("Head-to-head", value: $vm.weights.headToHead)
                    Button("Reset to defaults") { vm.resetWeights() }
                } header: {
                    Text("How much each signal counts")
                } footer: {
                    Text("Weights are relative. Signals with no data (for example, no player ratings) are skipped automatically.")
                }

                Section {
                    if let result = vm.backtest {
                        LabeledContent("Games tested", value: "\(result.gamesEvaluated)")
                        LabeledContent("Picked the winner", value: String(format: "%.1f%%", result.accuracy * 100))
                        LabeledContent("Always pick home", value: String(format: "%.1f%%", result.alwaysHomeAccuracy * 100))
                        LabeledContent("Brier score", value: String(format: "%.3f", result.brierScore))
                    } else {
                        Text("Not enough games to test yet.")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Back-test")
                } footer: {
                    Text("Replays the season: each game is predicted using only the games before it. Player ratings are excluded because they only reflect today's rosters. Brier score: 0 is perfect, 0.25 is a coin flip, lower is better. Beating \"always pick home\" is the bar to clear.")
                }
            }
            .navigationTitle("Model")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func weightRow(_ title: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: "%.0f%%", value.wrappedValue * 100))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(value: value, in: 0...1)
        }
    }
}
