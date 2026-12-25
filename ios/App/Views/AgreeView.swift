import SwiftUI

/// Shown once, before the first message is sent.
struct AgreeView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 16) {
                    LogoMark.adaptive.frame(width: 84)
                    Text("Before you start").font(.title.bold())
                }
                point("paperplane", "Your messages go to Google", "To answer you, your messages, attachments and instructions are sent to Google's Gemini through Almail AI's server.")
                point("person.2", "People may read them", "Google may use them to improve its products, and people may review them. Don't share anything confidential.")
                point("globe", "It can search the web", "When it needs to look something up, its search words go to Tavily or Wikipedia.")
                point("iphone", "Your chats stay on this device", "They're saved only here, and you can delete them at any time.")
                point("18.circle", "For adults", "Almail AI is for people aged 18 and over.")
            }
            .padding(24)
            .padding(.top, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 10) {
                Button("I'm 18 or over, and I agree") { store.agree() }
                    .buttonStyle(.glassProminent)
                    .foregroundStyle(.white)
                Button("Not now") { dismiss() }.buttonStyle(.glass).tint(.primary)
            }
            .font(.headline)
            .buttonSizing(.flexible)
            .controlSize(.large)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .presentationDetents([.large])
    }

    private func point(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol).font(.title2).foregroundStyle(Color.highlight).frame(width: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
