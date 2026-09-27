import SwiftUI

@main
struct QuipuApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("Quipu", id: "main") {
            ContentView()
                .environmentObject(model)
                .task { await model.launch() }
        }
        .defaultSize(width: 1_050, height: 680)

        Settings {
            PreferencesView()
                .environmentObject(model)
        }

        MenuBarExtra {
            MenuBarView()
                .environmentObject(model)
        } label: {
            Image(systemName: model.isRecording ? "record.circle.fill" : "waveform")
        }
        .menuBarExtraStyle(.menu)
    }
}
