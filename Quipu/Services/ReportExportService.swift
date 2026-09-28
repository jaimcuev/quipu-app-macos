import AppKit
import Foundation
import UniformTypeIdentifiers

/// Exports, prints and copies reports/transcripts via AppKit panels — split out of `AppModel`
/// so its recording/processing orchestration isn't tangled with file-picker and print-panel
/// plumbing. Each method returns an error description on failure instead of throwing, since the
/// caller only ever needs to surface it as `alertMessage`.
@MainActor
struct ReportExportService {
    func exportReport(_ record: MeetingReportRecord, from session: MeetingSession) -> String? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.nameFieldStringValue = "\(session.title) - \(record.templateName).md"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            try record.report.markdown(transcript: session.transcript).write(to: url, atomically: true, encoding: .utf8)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func exportTranscript(_ session: MeetingSession) -> String? {
        guard let transcript = session.transcript else { return nil }
        return save(text: transcript.plainText, suggestedName: "\(session.title).txt", contentType: .plainText)
    }

    func exportSubtitles(_ session: MeetingSession) -> String? {
        guard let transcript = session.transcript else { return nil }
        let subtitles = transcript.segments.enumerated().map { index, segment in
            "\(index + 1)\n\(segment.startTime.srtTimestamp) --> \(segment.endTime.srtTimestamp)\n\(segment.speaker): \(segment.text)"
        }.joined(separator: "\n\n")
        return save(text: subtitles, suggestedName: "\(session.title).srt", contentType: UTType(filenameExtension: "srt") ?? .plainText)
    }

    func printReport(_ record: MeetingReportRecord, from session: MeetingSession) {
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 595, height: 842))
        textView.string = record.report.markdown(transcript: session.transcript)
        textView.isEditable = false
        textView.font = .systemFont(ofSize: 12)
        NSPrintOperation(view: textView).run()
    }

    func copyReport(_ record: MeetingReportRecord, from session: MeetingSession) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(record.report.markdown(transcript: session.transcript), forType: .string)
    }

    func copyTranscript(_ session: MeetingSession) {
        guard let transcript = session.transcript else { return }
        copy(transcript.plainText)
    }

    func copyTranscriptSegment(_ segment: TranscriptSegment) {
        copy("[\(segment.startTime.timestamp)] \(segment.speaker): \(segment.text)")
    }

    func copyText(_ text: String) {
        copy(text)
    }

    func openFolder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private func save(text: String, suggestedName: String, contentType: UTType) -> String? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [contentType]
        panel.nameFieldStringValue = suggestedName
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
