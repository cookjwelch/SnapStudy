import SwiftUI

/// App settings. For now it holds the Labs section with the experimental features.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(LabsKey.conceptMap) private var conceptMapEnabled = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $conceptMapEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Concept Map")
                            Text("See how ideas connect across your decks.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Labs")
                } footer: {
                    Text("Experimental features. When a feature is off, it is completely hidden.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
