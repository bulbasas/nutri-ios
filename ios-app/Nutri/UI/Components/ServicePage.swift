import SafariServices
import SwiftUI

/// A page of the site shown over the app: the privacy policy, the terms, the data sources.
///
///     @State private var page: ServicePage?
///     Button("Privacy") { page = .privacy }
///     ....servicePage($page)
enum ServicePage: String, Identifiable, Hashable {
    case privacy, terms, sources
    var id: String { rawValue }
    var url: URL { Service.page(rawValue) }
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
