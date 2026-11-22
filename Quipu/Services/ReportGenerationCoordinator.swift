import Foundation

/// Runs independent report requests with bounded concurrency. Persistence remains with the
/// caller; each callback contains all completed reports in the original template order.
struct ReportGenerationCoordinator {
    struct Failure {
        let templateName: String
        let message: String
    }

    struct Outcome {
        var failures: [Failure] = []
        var wasCancelled = false
    }

    let service: any MeetingAnalysisService
    var concurrencyLimit = 3

    @MainActor
    func run(
        session: MeetingSession,
        transcript: MeetingTranscript,
        templates: [ReportTemplate],
        onProgress: ([MeetingReportRecord]) async -> Void
    ) async -> Outcome {
        precondition(concurrencyLimit > 0)
        var outcome = Outcome()
        var completed: [Int: MeetingReportRecord] = [:]
        await withTaskGroup(of: (Int, Result<MeetingReport, Error>).self) { group in
            var pending = templates.enumerated().makeIterator()
            func enqueueNext() {
                guard let (index, template) = pending.next() else { return }
                group.addTask {
                    do {
                        return (index, .success(try await service.analyze(session: session, transcript: transcript, template: template)))
                    } catch {
                        return (index, .failure(error))
                    }
                }
            }
            for _ in 0 ..< min(concurrencyLimit, templates.count) { enqueueNext() }
            for await (index, result) in group {
                let template = templates[index]
                switch result {
                case .success(let report):
                    completed[index] = MeetingReportRecord(
                        templateID: template.id,
                        templateName: template.name,
                        templateInstructions: template.instructions,
                        report: report
                    )
                    await onProgress(completed.keys.sorted().compactMap { completed[$0] })
                case .failure(let error) where error is CancellationError:
                    outcome.wasCancelled = true
                    group.cancelAll()
                case .failure(let error):
                    outcome.failures.append(Failure(templateName: template.name, message: error.localizedDescription))
                }
                if !outcome.wasCancelled { enqueueNext() }
            }
        }
        return outcome
    }
}
