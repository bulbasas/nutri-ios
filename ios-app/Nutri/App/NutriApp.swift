import SwiftUI

@main
struct NutriApp: App {
    @State private var launcher = Launcher()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            LaunchView(launcher: launcher)
        }
        .onChange(of: scenePhase) { _, phase in launcher.follow(phase) }
        .backgroundTask(.appRefresh(BackgroundRefresh.id)) { [launcher] in await launcher.refreshInBackground() }
    }
}

/// Makes the `AppModel`: the real one, or the one of the demo when a UI test or a script for screenshots asks for it.
@MainActor @Observable
final class Launcher {
    private(set) var app: AppModel?
    private(set) var failure: String?

    init() { open() }

    /// The folders of the app are closed until the first unlock after a restart: then it is tried again when the app is opened.
    func open() {
        guard app == nil else { return }
        #if DEBUG
        if DemoLaunch.isOn {
            app = DemoLaunch.demo.app
            return
        }
        #endif
        do {
            app = try AppModel.live()
            failure = nil
        } catch { failure = ErrorText.text(error) }
    }
    func start() async {
        #if DEBUG
        if DemoLaunch.isOn { return await DemoLaunch.demo.start(DemoLaunch.screen) }
        #endif
        await app?.start()
    }

    func follow(_ phase: ScenePhase) {
        switch phase {
        case .active:
            open()
            Task { await app?.becameActive() }
        case .background: app?.wentToBackground()
        default: break
        }
    }
    func refreshInBackground() async {
        open()
        await app?.refreshInBackground()
    }
}

private struct LaunchView: View {
    let launcher: Launcher

    var body: some View {
        if let app = launcher.app {
            root
                .appEnvironment(app)
                .onOpenURL { app.open($0) }
                .task { await launcher.start() }
        } else {
            LoadFailure("nutri could not be opened", reason: launcher.failure) { launcher.open() }
        }
    }
    @ViewBuilder
    private var root: some View {
        #if DEBUG
        if DemoLaunch.isOn, DemoLaunch.screen == .widgets { WidgetsGallery() } else { RootView() }
        #else
        RootView()
        #endif
    }
}

extension View {
    /// What every screen finds in its environment. Sheets get it from the screen they are opened on.
    func appEnvironment(_ app: AppModel) -> some View {
        environment(app)
            .environment(\.platform, app.platform)
            .environment(\.photoLibrary, app.photos)
            // Times of entries are shown by the clock of the profile, wherever the phone is.
            .environment(\.timeZone, app.clock.timeZone)
            .tint(Theme.ink)
    }
}
