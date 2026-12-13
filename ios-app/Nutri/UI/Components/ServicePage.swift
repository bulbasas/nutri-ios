import SafariServices
import SwiftUI

/// A page of the site shown over the app: the privacy policy, the terms, the data sources, how the composition score is calculated.
///
///     @State private var page: ServicePage?
///     Button("Privacy") { page = .privacy }
///     ....servicePage($page)
enum ServicePage: String, Identifiable, Hashable {
    case privacy, terms, sources
    /// The part of the data sources that says how the score of a food is calculated: /sources#score.
    case score
    var id: String { rawValue }
    var url: URL {
        guard self == .score else { return Service.page(rawValue) }
        let sources = Service.page(ServicePage.sources.rawValue)
        var parts = URLComponents(url: sources, resolvingAgainstBaseURL: false)
        parts?.fragment = "score"
        return parts?.url ?? sources
    }
}

extension View {
    func servicePage(_ page: Binding<ServicePage?>) -> some View {
        sheet(item: page) { SafariPage(url: $0.url).ignoresSafeArea() }
    }
}

private struct SafariPage: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
