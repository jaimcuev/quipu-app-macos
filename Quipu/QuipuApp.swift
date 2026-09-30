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

                    Button(model.captureStatus.microphone == .muted ? "Activar micrófono" : "Silenciar micrófono", systemImage: model.captureStatus.microphone == .muted ? "mic.slash" : "mic") {
                        Task { await model.toggleMicrophoneCapture() }
                    }
                    .keyboardShortcut("m", modifiers: [.command, .shift])
                    .disabled(model.captureStatus.microphone != .recording && model.captureStatus.microphone != .muted)

                    Button(model.captureStatus.systemAudio == .muted ? "Activar audio del sistema" : "Silenciar audio del sistema", systemImage: model.captureStatus.systemAudio == .muted ? "speaker.slash" : "speaker.wave.2") {
                        Task { await model.toggleSystemAudioCapture() }
                    }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                    .disabled(model.captureStatus.systemAudio != .recording && model.captureStatus.systemAudio != .muted)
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
