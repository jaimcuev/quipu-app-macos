import SwiftUI

@main
struct QuipuApp: App {
    @StateObject private var model = AppModel(importsFromICloud: true, allowsLiveTranscription: true)

    @AppStorage(AppLanguage.preferenceKey) private var language = AppLanguage.defaultLanguage.rawValue

    var body: some Scene {
        Window("Quipu", id: "main") {
            LocalizedContent {
                ContentView().environmentObject(model)
            }
            .task { await model.launch() }
        }
        .defaultSize(width: 1_050, height: 680)
        .commands {
            SidebarCommands()

            CommandMenu(String(localized: "Reunión", bundle: (AppLanguage.resolve(preference: language)).resourceBundle)) {
                Button(String(localized: "Nueva grabación…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "record.circle") {
                    model.isPresentingRecordingSetup = true
                }
                .keyboardShortcut("n", modifiers: .command)

                Button(String(localized: "Importar audio…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "square.and.arrow.down") {
                    Task { await model.importAudio() }
                }
                .keyboardShortcut("i", modifiers: .command)
                .disabled(model.isBusy)

                if model.isRecording {
                    Divider()

                    Button(String(localized: "Detener grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "stop.circle") {
                        Task { await model.stopRecording() }
                    }
                    .keyboardShortcut(".", modifiers: .command)

                    Button(model.captureStatus.microphone == .muted ? String(localized: "Activar micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Silenciar micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: model.captureStatus.microphone == .muted ? "mic.slash" : "mic") {
                        Task { await model.toggleMicrophoneCapture() }
                    }
                    .keyboardShortcut("m", modifiers: [.command, .shift])
                    .disabled(model.captureStatus.microphone != .recording && model.captureStatus.microphone != .muted)

                    Button(model.captureStatus.systemAudio == .muted ? String(localized: "Activar audio del sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Silenciar audio del sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: model.captureStatus.systemAudio == .muted ? "speaker.slash" : "speaker.wave.2") {
                        Task { await model.toggleSystemAudioCapture() }
                    }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                    .disabled(model.captureStatus.systemAudio != .recording && model.captureStatus.systemAudio != .muted)
                }
            }
        }

        Settings {
            LocalizedContent {
                PreferencesView().environmentObject(model)
            }
        }

        MenuBarExtra {
            LocalizedContent {
                MenuBarView().environmentObject(model)
            }
        } label: {
            Image(systemName: model.isRecording ? "record.circle.fill" : "waveform")
        }
        .menuBarExtraStyle(.menu)
    }
}
