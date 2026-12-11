import SwiftUI

/// The capsules of nutri. Buttons differ by shape and filling, not by the color of their words.
///
///     Button("Log") { ... }.buttonStyle(.capsule)                    // outlined: the action of a row
///     Button("Connect") { ... }.buttonStyle(.capsule(.field))        // gray: secondary, a value that can be changed
///     Button("Log to Dinner") { ... }.buttonStyle(.capsule(.action)) // filled, full width: the main action of a screen
struct CapsuleButtonStyle: ButtonStyle {
    enum Kind { case outline, field, action, warning }
    let kind: Kind

    func makeBody(configuration: Configuration) -> some View {
        CapsuleLabel(kind: kind, isPressed: configuration.isPressed) { configuration.label }
    }
}

extension ButtonStyle where Self == CapsuleButtonStyle {
    static var capsule: CapsuleButtonStyle { CapsuleButtonStyle(kind: .outline) }
    static func capsule(_ kind: CapsuleButtonStyle.Kind) -> CapsuleButtonStyle { CapsuleButtonStyle(kind: kind) }
}

private struct CapsuleLabel<Label: View>: View {
    let kind: CapsuleButtonStyle.Kind
    let isPressed: Bool
    @ViewBuilder let label: () -> Label
    @Environment(\.isEnabled) private var isEnabled

    private var isMain: Bool { kind == .action }

    var body: some View {
        label()
            .font(isMain ? Typo.button : Typo.rowSub.weight(.semibold))
            .foregroundStyle(ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, isMain ? Space.s5 : Space.s4)
            .padding(.vertical, Space.s2)
            .frame(maxWidth: isMain ? .infinity : nil, minHeight: isMain ? 54 : 36)
            .background(fill, in: Capsule())
            .overlay { outline }
            // 36 points to look at, 44 to tap.
            .padding(.vertical, isMain ? 0 : Space.s1)
            .contentShape(Rectangle())
            .opacity(opacity)
            .animation(Motion.quick, value: isPressed)
    }

    private var opacity: Double { isEnabled ? (isPressed ? 0.6 : 1) : 0.4 }
    private var ink: Color {
        switch kind {
        case .action: Theme.onAction
        case .warning: Theme.over
        case .outline, .field: Theme.ink
        }
    }
    private var fill: Color {
        switch kind {
        case .action: Theme.action
        case .field: Theme.field
        case .outline, .warning: Color.clear
        }
    }
    @ViewBuilder
    private var outline: some View {
        switch kind {
        case .outline: Capsule().strokeBorder(Theme.ink.opacity(0.35), lineWidth: Rule.strong)
        case .warning: Capsule().strokeBorder(Theme.over, lineWidth: Rule.strong)
        case .field, .action: EmptyView()
        }
    }
}

/// An amount as a button.
///
///     AmountCapsule("150 g", isAdding: true, spoken: "Log 150 grams, Chicken breast") { ... }   // "+ 150 g": logs at once
///     AmountCapsule("28 g", name: "1 slice", isAdding: true, spoken: ...) { ... }                // the portion over its weight
///     AmountCapsule("180 g", spoken: "Amount: 180 grams") { ... }                                // opens the input
///     AmountCapsule("100 g", isDoubtful: true, spoken: ...) { ... }                              // a guess that has to be checked
struct AmountCapsule: View {
    private let amount: String
    private let name: String?
    private let isAdding: Bool
    private let isDoubtful: Bool
    private let spoken: String
    private let action: () -> Void

    /// `amount` and `spoken` are ready texts: see `Wording.amount` and `Wording.spokenAmount`.
    init(_ amount: String, name: String? = nil, isAdding: Bool = false, isDoubtful: Bool = false, spoken: String, action: @escaping () -> Void) {
        self.amount = amount
        self.name = name.map(Self.short)
        self.isAdding = isAdding
        self.isDoubtful = isDoubtful
        self.spoken = spoken
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s1) {
                if isAdding { Image(systemName: "plus") }
                if let name {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: name)
                        Text(verbatim: amount).font(Typo.micro)
                    }
                    // Two lines, and still no taller than a place to tap.
                    .padding(.vertical, -Space.s1)
                } else {
                    Text(verbatim: amount)
                }
            }
            .monospacedDigit()
            .lineLimit(1)
        }
        .buttonStyle(.capsule(kind))
        .fixedSize()
        .accessibilityLabel(Text(verbatim: spoken))
    }

    /// A portion of one's own may be called anything, and the name of the food needs its place.
    private static func short(_ name: String) -> String { name.count <= 20 ? name : name.prefix(19) + "…" }
    private var kind: CapsuleButtonStyle.Kind { isDoubtful ? .warning : .field }
}

#Preview("Capsules") {
    VStack(spacing: Space.s4) {
        HStack(spacing: Space.s3) {
            AmountCapsule("150 g", isAdding: true, spoken: "Log 150 grams") {}
            AmountCapsule("28 g", name: "1 slice", isAdding: true, spoken: "Log 1 slice, 28 grams") {}
            AmountCapsule("180 g", spoken: "Amount: 180 grams") {}
            AmountCapsule("100 g", isDoubtful: true, spoken: "Amount: 100 grams, check it") {}
        }
        Button("Log") {}.buttonStyle(.capsule)
        Button("Connect") {}.buttonStyle(.capsule(.field))
        Button("Log to Dinner") {}.buttonStyle(.capsule(.action))
        Button("Log to Dinner") {}.buttonStyle(.capsule(.action)).disabled(true)
    }
    .padding(Space.s5)
    .background(Theme.bg)
}
