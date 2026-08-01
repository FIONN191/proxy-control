import AppKit
import SwiftUI

@main
struct ProxyControlApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("代理中控", id: "main") {
            MenuContentView(model: model, presentation: .mainWindow)
                .onAppear { model.startMonitoring() }
        }
        .defaultSize(width: 520, height: 760)
        .commands {
            CommandGroup(replacing: .appTermination) {
                Button("退出代理中控") {
                    model.quit()
                }
                .keyboardShortcut("q")
                .disabled(!model.canQuit)
            }
        }

        MenuBarExtra {
            MenuContentView(model: model, presentation: .menuBar)
                .onAppear { model.startMonitoring() }
        } label: {
            Label("代理中控", systemImage: model.menuBarSymbol)
        }
        .menuBarExtraStyle(.window)
    }
}
