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
        .commands {
            SidebarCommands()

            CommandMenu("Reunión") {
                Button("Nueva grabación…", systemImage: "record.circle") {
                    model.isPresentingRecordingSetup = true
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("Importar audio…", systemImage: "square.and.arrow.down") {
                    Task { await model.importAudio() }
                }
                .keyboardShortcut("i", modifiers: .command)
                .disabled(model.isBusy)

                if model.isRecording {
                    Divider()

                    Button("Detener grabación", systemImage: "stop.circle") {
                        Task { await model.stopRecording() }
                    }
                    .keyboardShortcut(".", modifiers: .command)
                }
            }
        }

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
