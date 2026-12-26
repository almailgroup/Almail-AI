import SafariServices
import SwiftUI

/// Where a link in a reply opens.
enum LinkPlace: String, CaseIterable, Identifiable {
    case app, browser

    var id: Self { self }
}

/// Shows a page on top of the app, in Apple's own viewer. It has a button that opens the page in the person's browser,
/// and keeps what they do there to itself.
@MainActor
enum WebPage {
    /// Only web pages can be shown. Says whether this was one.
    static func show(_ url: URL, theme: Theme) -> Bool {
        // The viewer only takes these two, in small letters.
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: true), let scheme = parts.scheme?.lowercased(),
              ["http", "https"].contains(scheme), parts.host?.isEmpty == false else { return false }
        parts.scheme = scheme
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let page = parts.url, var top = scene?.keyWindow?.rootViewController else { return false }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        // Tapped twice.
        if top is SFSafariViewController { return true }
        UIApplication.shared.hideKeyboard()
        let viewer = SFSafariViewController(url: page)
        viewer.dismissButtonStyle = .close
        viewer.overrideUserInterfaceStyle = switch theme {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "pageAsSheet") { viewer.modalPresentationStyle = .pageSheet }
        #endif
        top.present(viewer, animated: true)
        return true
    }
}
