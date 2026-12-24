import SwiftUI

struct SettingsView: View {
    @Environment(ChatStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var isAskingToDelete = false

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            Form {
                Section {
                    TextField("For example: I run a small shop. Keep answers short.", text: $settings.instructions, axis: .vertical)
                        .lineLimit(3...8)
                        .accessibilityLabel("Instructions")
                } header: {
                    Text("Instructions")
                } footer: {
                    Text("Tell Almail AI about you, or how you'd like it to reply. Used in every chat.")
                }

                Section {
                    Picker("Theme", selection: $settings.theme) {
                        Text("Auto").tag(Theme.system)
                        Text("Light").tag(Theme.light)
                        Text("Dark").tag(Theme.dark)
                    }
                    Toggle("Moving background", isOn: $settings.movingBackground)
                    Toggle("Haptics", isOn: $settings.haptics)
                }

                Section {
                    Picker("Voice typing", selection: $settings.voiceLanguage) {
                        Text("Auto").tag(String?.none)
                        ForEach(VoiceLanguage.choices, id: \.self) { Text(VoiceLanguage.name($0)).tag(String?.some($0)) }
                    }
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        LabeledContent("Language") {
                            HStack(spacing: 5) {
                                Text(VoiceLanguage.name(Locale.current.language.languageCode?.identifier ?? "en"))
                                Image(systemName: "arrow.up.forward").font(.footnote)
                            }
                        }
                    }
                    .foregroundStyle(.primary)
                }

                Section {
                    Button("Delete all chats", role: .destructive) { isAskingToDelete = true }
                        .disabled(store.saved.isEmpty)
                        .confirmationDialog("Delete every chat? This can't be undone.", isPresented: $isAskingToDelete, titleVisibility: .visible) {
                            Button("Delete all chats", role: .destructive) {
                                store.deleteAll()
                                dismiss()
                            }
                        }
                } header: {
                    Text("Privacy")
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your messages, attachments and instructions are sent to Google's Gemini to get an answer. Google may use them to improve its products, and people may review them, so don't share anything confidential. Your chats are saved only on this device.")
                        Text("Voice typing is turned into text on this device where the language allows. Otherwise Apple may receive the sound.")
                        Text("Almail AI is for people aged 18 and over.")
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark", role: .confirm) { dismiss() }
                }
            }
        }
        .preferredColorScheme(settings.theme.colorScheme)
    }
}
