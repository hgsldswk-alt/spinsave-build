import SwiftUI

@main
struct JinTianApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Group {
                if !model.data.onboarded {
                    OnboardingView()
                } else if model.waitingForFirstPaywall {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.background)
                } else if model.shouldShowFirstPaywall {
                    PaywallView(continueToHome: model.closeFirstPaywall)
                        .onAppear { model.firstPaywallDidAppear() }
                } else {
                    HomeView()
                }
            }.environmentObject(model)
                .tint(Palette.mint)
                .onOpenURL { model.openWidgetLink($0) }
                .task { await model.start() }
                .onChange(of: phase) { _, value in
                    if value == .active { Task { await model.start() } }
                }
        }
    }
}
