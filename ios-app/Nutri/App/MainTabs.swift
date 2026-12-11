import SwiftUI

/// The four places of the app. "Add" stands apart, as a button of its own on iOS 26.
struct MainTabs: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        TabView(selection: tab) {
            Tab("Diary", systemImage: "list.bullet.rectangle", value: AppTab.diary) { DiaryScreen().notices(in: .diary) }
            Tab("Recipes", systemImage: "frying.pan", value: AppTab.recipes) { RecipesScreen().notices(in: .recipes) }
            Tab("Progress", systemImage: "chart.bar", value: AppTab.progress) { ProgressScreen().notices(in: .progress) }
            Tab("Add", systemImage: "plus", value: AppTab.add, role: .search) { AddScreen().notices(in: .add) }
        }
        .tabBarSteppingAside()
        .queueAccessory()
        .task { await app.followMidnight() }
    }

    /// Opening "Add" from the tab bar takes the day on the screen and the meal of this hour, like every other way to it.
    private var tab: Binding<AppTab> {
        Binding(get: { app.router.tab }, set: { new in
            if new == .add, app.router.tab != .add { app.openAdd() } else { app.router.tab = new }
        })
    }
}

private extension View {
    /// "Deleted · Undo" over the tab bar of the open tab.
    func notices(in tab: AppTab) -> some View { modifier(TabNotices(tab: tab)) }
    @ViewBuilder
    func tabBarSteppingAside() -> some View {
        if #available(iOS 26, *) { tabBarMinimizeBehavior(.onScrollDown) } else { self }
    }
    /// Over the tab bar, only while something waits for the network. Older systems have the same words at the top of the diary.
    func queueAccessory() -> some View { modifier(QueueAccessory()) }
}

private struct TabNotices: ViewModifier {
    let tab: AppTab
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        @Bindable var app = app
        content.undoBar(app.router.tab == tab && app.noticeHosts.isEmpty ? $app.notice : .constant(nil))
    }
}

private struct QueueAccessory: ViewModifier {
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: app.isWaitingForNetwork || app.isSending) { QueueStatus() }
        } else {
            content
        }
    }
}

/// "2 changes are waiting for the network", then "Sending…".
struct QueueStatus: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Label {
            if app.isSending { Text("Sending…") } else { Text("\(app.pendingCount) changes are waiting for the network") }
        } icon: {
            Image(systemName: app.isSending ? "icloud.and.arrow.up" : "icloud.slash")
        }
        .font(Typo.rowSub)
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, Space.s4)
    }
}
