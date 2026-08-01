import SwiftUI

@main
struct ProxyControlApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(model: model)
                .onAppear { model.startMonitoring() }
        } label: {
            Label("代理中控", systemImage: model.menuBarSymbol)
        }
        .menuBarExtraStyle(.window)
    }
}
