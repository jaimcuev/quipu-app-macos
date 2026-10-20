import AppKit
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Group {
            if model.isRecording {
                RecordingElapsedLabel(elapsedTimer: model.elapsedTimer)
                Label(String(localized: "Micrófono: \(model.captureStatus.microphone.label)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "mic")
                Label(String(localized: "Audio del sistema: \(model.captureStatus.systemAudio.label)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "speaker.wave.2")
                Button(model.captureStatus.microphone == .muted ? String(localized: "Activar micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Silenciar micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                    Task { await model.toggleMicrophoneCapture() }
                }
                .disabled(model.captureStatus.microphone != .recording && model.captureStatus.microphone != .muted)
                Button(model.captureStatus.systemAudio == .muted ? String(localized: "Activar audio del sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Silenciar audio del sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                    Task { await model.toggleSystemAudioCapture() }
                }
                .disabled(model.captureStatus.systemAudio != .recording && model.captureStatus.systemAudio != .muted)
                if let warning = model.captureSilenceWarning {
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                Divider()
                Button(String(localized: "Detener grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                    Task { await model.stopRecording() }
                }
            } else if model.phase == .processing || model.phase == .preparing {
                Label(model.processingStage?.label ?? String(localized: "Procesando…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "gearshape.2")
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { model.cancelProcessing() }
            } else {
                if let failedSession = model.sessions.first(where: { $0.status == .failed }) {
                    Label(String(localized: "Una reunión necesita atención", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Button(String(localized: "Revisar reunión", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                        openWindow(id: "main")
                        model.selection = failedSession.id
                    }
                    Divider()
                } else {
                    Label(String(localized: "Quipu está listo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "lock.shield")
                }
                Button(String(localized: "Iniciar grabación…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                    openWindow(id: "main")
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    model.isPresentingRecordingSetup = true
                }
                Button(String(localized: "Importar audio…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { Task { await model.importAudio() } }
            }

            Divider()
            Button(String(localized: "Abrir Quipu", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { openWindow(id: "main") }
            Button(String(localized: "Salir", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { NSApplication.shared.terminate(nil) }
        }
    }
}

/// Isolates the once-per-second clock tick to this tiny view instead of `MenuBarView`'s whole
/// body, mirroring `RecordingControl` in `ContentView.swift` (see `RecordingElapsedTimer`).
private struct RecordingElapsedLabel: View {
    @ObservedObject var elapsedTimer: RecordingElapsedTimer

    var body: some View {
        Label(String(localized: "Grabando · \(elapsedTimer.value.clock)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "record.circle.fill")
    }
}
