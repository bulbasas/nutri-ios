import NutriKit
import SwiftUI

/// What a row of the journal shows, worked out from an entry. Other lists (recipes, recent foods, a draft) fill it by hand.
struct RowContent: Hashable {
    enum Status: Hashable {
        case saved
        /// In the queue: the server does not have it yet.
        case waiting
        /// The server refused it. The reason is for the person.
        case refused(String)
    }

    var title: String
    /// "250 g · P 10 · F 7 · C 40"
    var subtitle: String
    var kcal: MarkedNumber
    var photoID: String?
    var status: Status = .saved
    /// The row as one sentence for VoiceOver.
    var spoken: String
}

extension RowContent {
    init(_ entry: DiaryEntry, status: Status = .saved) {
        title = entry.name
        subtitle = EntryText.subtitle(entry)
        kcal = EntryText.kcal(entry)
        photoID = entry.photoID
        self.status = status
        spoken = EntryText.spoken(entry, status: status)
    }
}

/// A row of the journal: the name and a quiet second line on the left, calories on the right. At least 56 points high.
/// With accessibility text sizes the calories move under the name.
///
///     Button { open(entry) } label: { EntryRow(RowContent(entry)) }.buttonStyle(.row)
struct EntryRow: View {
    private let content: RowContent
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ content: RowContent) { self.content = content }

    var body: some View {
        HStack(alignment: .center, spacing: Space.s3) {
            if let photo = content.photoID { PhotoThumb(photoID: photo) }
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Space.s1) {
                    words
                    MarkedText(content.kcal, .m)
                }
                Spacer(minLength: 0)
            } else {
                words
                Spacer(minLength: 0)
                MarkedText(content.kcal, .m)
            }
        }
        .padding(.vertical, Space.s2)
        .frame(maxWidth: .infinity, minHeight: Space.row, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: content.spoken))
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: content.title)
                .font(Typo.rowTitle)
                .foregroundStyle(Theme.ink)
                .lineLimit(3)
            if !content.subtitle.isEmpty {
                Text(verbatim: content.subtitle)
                    .font(Typo.rowSub)
                    .foregroundStyle(Theme.ink2)
            }
            statusLine
        }
        .multilineTextAlignment(.leading)
    }

    @ViewBuilder
    private var statusLine: some View {
        switch content.status {
        case .saved:
            EmptyView()
        case .waiting:
            Label("Waiting for the network", systemImage: "clock")
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink2)
        case .refused(let reason):
            Label("Not saved: \(reason)", systemImage: "exclamationmark.circle")
                .font(Typo.rowSub.weight(.semibold))
                .foregroundStyle(Theme.over)
        }
    }
}

/// The texts of an entry, the same in the journal, in the entry sheet and in the details of the day.
enum EntryText {
    static func kcal(_ entry: DiaryEntry) -> MarkedNumber {
        NumberText.app.marked(entry.nutrients.kcal, .entry(isEstimated: entry.isEstimated))
    }
    /// "250 g · P 10 · F 7 · C 40"
    static func subtitle(_ entry: DiaryEntry) -> String {
        Wording.amount(entry.amount, unit: entry.unit) + " · " + macros(entry.nutrients)
    }
    /// "P 10 · F 0.5 · C —". The values are for the whole amount.
    static func macros(_ n: Nutrients) -> String {
        [Nutrient.protein, .fat, .carbs]
            .map { $0.letter + "\u{A0}" + NumberText.app(n[$0], digits: digits(n[$0])) }
            .joined(separator: " · ")
    }
    /// Tenths matter only in small numbers: "0.5", but "46".
    private static func digits(_ value: Double?) -> Int { (value ?? 0) < 10 ? 1 : 0 }

    /// "Borsch with sour cream, 350 grams, about 215 kilocalories, logged by Claude at 13:12"
    static func spoken(_ entry: DiaryEntry, status: RowContent.Status = .saved) -> String {
        var parts = [entry.name, Wording.spokenAmount(entry.amount, unit: entry.unit)]
        parts.append(Wording.spoken(kcal(entry), Wording.spokenKcal))
        if let author = Authorship(entry) { parts.append(author.text) }
        switch status {
        case .saved: break
        case .waiting: parts.append(String(localized: "Waiting for the network"))
        case .refused(let reason): parts.append(String(localized: "Not saved: \(reason)"))
        }
        return parts.joined(separator: ", ")
    }
}

/// Rows press with a quiet background instead of fading.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Theme.field : Color.clear)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}
extension ButtonStyle where Self == RowButtonStyle {
    static var row: RowButtonStyle { RowButtonStyle() }
}

extension View {
    /// A row of a plain `List` in nutri's way: the screen's background, 20 points at the sides, no system separators.
    /// Rows draw the thin line themselves: see `hairline()`.
    func journalRow(top: CGFloat = 0, bottom: CGFloat = 0) -> some View {
        listRowInsets(EdgeInsets(top: top, leading: Space.s5, bottom: bottom, trailing: Space.s5))
            .listRowBackground(Theme.bg)
            .listRowSeparator(.hidden)
    }
    /// A row of a plain `List` that lies on a card: the rows of one section follow each other on one card, and each stays a row of its own with
    /// its swipes and menu. The first one has the round top, the last one the round bottom and the gap to what comes next.
    func cardRow(isFirst: Bool = false, isLast: Bool = false) -> some View {
        let side = Space.s5 + Space.s4
        return listRowInsets(EdgeInsets(top: isFirst ? Space.s2 : 0, leading: side, bottom: isLast ? Space.s2 + Space.s4 : 0, trailing: side))
            .listRowBackground(CardPiece(isFirst: isFirst, isLast: isLast)
                .padding(.horizontal, Space.s5)
                .padding(.bottom, isLast ? Space.s4 : 0)
                .background(Theme.bg))
            .listRowSeparator(.hidden)
    }
    /// The thin line between two rows of one section.
    func hairline(_ isShown: Bool = true) -> some View {
        overlay(alignment: .top) {
            if isShown { Theme.line.frame(height: Rule.hair) }
        }
    }
}

#Preview("Entry rows") {
    ScrollView {
        VStack(spacing: 0) {
            ForEach(DiaryEntry.samples) { entry in
                EntryRow(RowContent(entry)).hairline()
            }
            EntryRow(RowContent(DiaryEntry.samples[0], status: .waiting)).hairline()
            EntryRow(RowContent(DiaryEntry.samples[1], status: .refused("the product was deleted"))).hairline()
        }
        .padding(Space.s5)
    }
    .background(Theme.bg)
}

#Preview("Entry rows: accessibility size") {
    VStack(spacing: 0) {
        EntryRow(RowContent(DiaryEntry.samples[0]))
        EntryRow(RowContent(DiaryEntry.samples[3])).hairline()
    }
    .padding(Space.s5)
    .background(Theme.bg)
    .dynamicTypeSize(.accessibility2)
}
