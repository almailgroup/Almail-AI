import SwiftUI

struct SettingsView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { CustomizeView() } label: {
                        SettingLabel("Customize", detail: "Themes, and how Almail AI replies", symbol: "slider.horizontal.3")
                    }
                }
                .listRowBackground(Color.card)
                Section {
                    NavigationLink { GeneralView() } label: { SettingLabel("General", symbol: "gearshape") }
                    NavigationLink { VoiceView() } label: { SettingLabel("Voice", symbol: "waveform") }
                    NavigationLink { PrivacyView() } label: { SettingLabel("Privacy and data", symbol: "lock.shield") }
                }
                .listRowBackground(Color.card)
                Section {
                } footer: {
                    VStack(spacing: 10) {
                        LogoMark.adaptive.frame(width: 64)
                        Text(verbatim: "Almail AI \(version)")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                }
            }
            .settingsPage("Settings")
            .toolbar { CloseButton() }
        }
        .modifier(SheetLook())
    }

    private var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return "\(info["CFBundleShortVersionString"] ?? "") (\(info["CFBundleVersion"] ?? ""))"
    }
}

/// How the app looks, what Almail AI should know, and how it should reply.
struct CustomizeView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ChatStore.self) private var store

    var body: some View {
        @Bindable var settings = settings
        List {
            Section {
                BackdropPicker()
                    .padding(6)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } header: {
                Text("Themes")
            } footer: {
                Text("Tap a theme to preview it first.")
            }
            if settings.backdrop == .aurora {
                Section("Aurora color") {
                    TintPicker(tint: $settings.tint)
                        .listRowInsets(EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6))
                        .listRowBackground(Color.card)
                }
            }
            Section {
                Toggle("Moving background", isOn: $settings.movingBackground)
                    .disabled(settings.backdrop == .plain)
                    .onChange(of: settings.movingBackground) { store.play(settings.movingBackground ? .on : .off) }
                    .listRowBackground(Color.card)
            }
            Section {
                TextField("For example: I run a small shop. Keep answers short.", text: $settings.instructions, axis: .vertical)
                    .lineLimit(6...14)
                    .accessibilityLabel("Instructions")
                    .listRowBackground(Color.card)
            } header: {
                Text("Instructions")
            } footer: {
                Text("Tell Almail AI about you, or how you'd like it to reply. Used in every chat.")
            }
        }
        .settingsPage("Customize")
    }
}

private struct GeneralView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ChatStore.self) private var store

    var body: some View {
        @Bindable var settings = settings
        List {
            Section {
                Picker("Appearance", selection: $settings.theme) {
                    Text("Auto").tag(Theme.system)
                    Text("Light").tag(Theme.light)
                    Text("Dark").tag(Theme.dark)
                }
                Picker("Haptics", selection: $settings.haptics) {
                    Text("Off").tag(HapticLevel.off)
                    Text("Soft").tag(HapticLevel.soft)
                    Text("Strong").tag(HapticLevel.strong)
                }
            }
            .listRowBackground(Color.card)
            .onChange(of: settings.theme) { store.play(.tap) }
            // Shows what was chosen.
            .onChange(of: settings.haptics) { store.play(.think) }
            Section {
                Picker("Open links", selection: $settings.links) {
                    Text("In the app").tag(LinkPlace.app)
                    Text("In your browser").tag(LinkPlace.browser)
                }
                .listRowBackground(Color.card)
            } footer: {
                Text("Pages opened in the app have a button for your browser too.")
            }
            .onChange(of: settings.links) { store.play(.tap) }
            Section {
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
            .listRowBackground(Color.card)
        }
        .settingsPage("General")
    }
}

private struct VoiceView: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        List {
            Section {
                Picker("Voice typing", selection: $settings.voiceLanguage) {
                    Text("Auto").tag(String?.none)
                    ForEach(VoiceLanguage.choices, id: \.self) { Text(VoiceLanguage.name($0)).tag(String?.some($0)) }
                }
                .listRowBackground(Color.card)
            } footer: {
                Text("Voice typing is turned into text on this device where the language allows. Otherwise Apple may receive the sound.")
            }
        }
        .settingsPage("Voice")
    }
}

private struct PrivacyView: View {
    @Environment(ChatStore.self) private var store
    @State private var isAskingToDelete = false

    var body: some View {
        List {
            Section {
                Button("Delete all chats", systemImage: "trash", role: .destructive) { isAskingToDelete = true }
                    .foregroundStyle(store.saved.isEmpty ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.red))
                    .disabled(store.saved.isEmpty)
                    .confirmationDialog("Delete every chat? This can't be undone.", isPresented: $isAskingToDelete, titleVisibility: .visible) {
                        Button("Delete all chats", role: .destructive) { store.deleteAll() }
                    }
                    .listRowBackground(Color.card)
            } footer: {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Your messages, attachments and instructions are sent to Google's Gemini to get an answer. When it searches the web, the search words go to Tavily or Wikipedia. Google may use your messages to improve its products, and people may review them, so don't share anything confidential. Your chats are saved only on this device.")
                    Text("Almail AI is for people aged 18 and over.")
                }
                .padding(.top, 6)
            }
        }
        .settingsPage("Privacy and data")
    }
}

// MARK: The look they share

private struct SettingLabel: View {
    var title: LocalizedStringKey
    var detail: LocalizedStringKey?
    var symbol: String

    init(_ title: LocalizedStringKey, detail: LocalizedStringKey? = nil, symbol: String) {
        self.title = title
        self.detail = detail
        self.symbol = symbol
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.body.weight(.medium)).foregroundStyle(Color.highlight).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium))
                if let detail { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
            }
        }
        .padding(.vertical, 5)
    }
}

private extension View {
    func settingsPage(_ title: LocalizedStringKey) -> some View {
        listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background { Color.page.ignoresSafeArea() }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
    }
}

/// A cross that closes the sheet.
struct CloseButton: ToolbarContent {
    @Environment(\.dismiss) private var dismiss

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Close", systemImage: "xmark") { dismiss() }.tint(.primary)
        }
    }
}

/// Follows the chosen theme, and shows any note above the sheet.
struct SheetLook: ViewModifier {
    @Environment(AppSettings.self) private var settings

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) { NoticeView() }
            .presentationBackground(Color.page)
            .preferredColorScheme(settings.theme.colorScheme)
    }
}
