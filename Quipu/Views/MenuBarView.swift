import AppKit
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Group {
            if model.isRecording {
                RecordingElapsedLabel(elapsedTimer: model.elapsedTimer)
                Label("Micrófono: \(model.captureStatus.microphone.label)", systemImage: "mic")
                Label("Audio del sistema: \(model.captureStatus.systemAudio.label)", systemImage: "speaker.wave.2")
                Button(model.captureStatus.microphone == .muted ? "Activar micrófono" : "Silenciar micrófono") {
                    Task { await model.toggleMicrophoneCapture() }
                }
                .disabled(model.captureStatus.microphone != .recording && model.captureStatus.microphone != .muted)
                Button(model.captureStatus.systemAudio == .muted ? "Activar audio del sistema" : "Silenciar audio del sistema") {
                    Task { await model.toggleSystemAudioCapture() }
                }
                .disabled(model.captureStatus.systemAudio != .recording && model.captureStatus.systemAudio != .muted)
                if let warning = model.captureSilenceWarning {
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                Divider()
                Button("Detener grabación") {
                    Task { await model.stopRecording() }
                }
            } else if model.phase == .processing || model.phase == .preparing {
                Label(model.processingStage?.label ?? "Procesando…", systemImage: "gearshape.2")
                Button("Cancelar") { model.cancelProcessing() }
            } else {
                if let failedSession = model.sessions.first(where: { $0.status == .failed }) {
                    Label("Una reunión necesita atención", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Button("Revisar reunión") {
                        openWindow(id: "main")
                        model.selection = failedSession.id
                    }
                    Divider()
                } else {
                    Label("Quipu está listo", systemImage: "lock.shield")
                }
                Button("Iniciar grabación…") {
                    openWindow(id: "main")
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    model.isPresentingRecordingSetup = true
                }
                Button("Importar audio…") { Task { await model.importAudio() } }
            }

            Divider()
            Button("Abrir Quipu") { openWindow(id: "main") }
            Button("Salir") { NSApplication.shared.terminate(nil) }
        }
    }
}

/// Isolates the once-per-second clock tick to this tiny view instead of `MenuBarView`'s whole
/// body, mirroring `RecordingControl` in `ContentView.swift` (see `RecordingElapsedTimer`).
private struct RecordingElapsedLabel: View {
    @ObservedObject var elapsedTimer: RecordingElapsedTimer

    var body: some View {
        Label("Grabando · \(elapsedTimer.value.clock)", systemImage: "record.circle.fill")
    }
}
