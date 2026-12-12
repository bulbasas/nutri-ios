import SwiftUI
import UIKit

/// Which part of the app is open: signing in, the consent or the diary, and the sheets over it.
struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        @Bindable var app = app
        @Bindable var router = app.router
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.bg)
            // The tabs show the capsule over their bar, a sheet inside itself.
            .undoBar(app.phase != .ready && app.noticeHosts.isEmpty ? $app.notice : .constant(nil))
            .sheet(item: $router.sheet) { SheetContent(sheet: $0).sheetNotices() }
            .background { WindowLook(appearance: app.settings.appearance) }
            .sensoryFeedback(trigger: app.feedback) { _, new in new?.haptic.feedback }
            .animation(Motion.of(Motion.quick, reduce: reduceMotion), value: app.phase)
    }

    @ViewBuilder
    private var content: some View {
        switch app.phase {
        case .starting: StartingScreen()
        case .updateRequired: UpdateRequiredScreen()
        case .signedOut, .expired: SignInScreen()
        case .consent(let me): ConsentScreen(me: me)
        case .ready: MainTabs()
        }
    }
}

/// The sheets of `router.sheet`. A screen inside closes itself with `dismiss`.
private struct SheetContent: View {
    let sheet: AppSheet

    var body: some View {
        switch sheet {
        case .profile: ProfileSheet()
        case .entry(let entry): EntrySheet(entry: entry)
        case .dayDetails: DayDetailsSheet()
        case .nutrients(let range): NutrientsSheet(range)
        case .calendar: CalendarSheet()
        case .gaps: GapsSheet()
        case .rejected: RejectedSheet()
        case .setPassword(let token): SetPasswordSheet(token: token)
        }
    }
}

/// The appearance the person has chosen, for the whole window. Not `preferredColorScheme`: the choice stands in the profile, which is a sheet,
/// and a sheet has its own scheme; going back to nil does not reach the one that is open. The window's style reaches everything in it, also
/// the questions of the system.
private struct WindowLook: UIViewRepresentable {
    let appearance: AppSettings.Appearance

    final class Probe: UIView {
        var style = UIUserInterfaceStyle.unspecified { didSet { apply() } }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }
        private func apply() { window?.overrideUserInterfaceStyle = style }
    }

    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: Probe, context: Context) {
        view.style = switch appearance {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Usually not seen: the account opens from the phone at once. It stays when the first start has no network.
private struct StartingScreen: View {
    @Environment(AppModel.self) private var app
    @State private var isSlow = false

    var body: some View {
        Group {
            if let failure = app.startFailure {
                LoadFailure(reason: failure) { Task { await app.start() } }
            } else if isSlow {
                ProgressView()
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(1))
            isSlow = true
        }
    }
}
