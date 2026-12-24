import AppKit
import ApplicationServices
import Foundation

/// Bounded spike for system-wide dictation. Not wired into the product UI.
/// Exit criterion: decide whether dictation belongs in Quipu.
enum DictationSpike {
    struct Result: Equatable {
        var accessibilityTrusted: Bool
        var canRegisterHotkey: Bool
        var canPaste: Bool
        var fitsMeetingRecorder: Bool
        var decision: String
    }

    /// Evaluates the spike without installing a global event tap in the shipping app.
    static func evaluate() -> Result {
        let trusted = AXIsProcessTrusted()
        return Result(
            accessibilityTrusted: trusted,
            canRegisterHotkey: true,
            canPaste: trusted,
            fitsMeetingRecorder: false,
            decision: "Discard dictation from the product. Quipu stays a meeting recorder with dual-track capture, local archive, and user-owned analysis CLIs. A global paste loop needs Accessibility permission and a different interaction model."
        )
    }
}
