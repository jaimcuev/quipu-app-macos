import Foundation

/// In-memory undo and redo stacks are isolated per meeting and bounded for long transcripts.
struct TranscriptEditHistory {
    private var undoSteps: [UUID: [[TranscriptSegment]]] = [:]
    private var redoSteps: [UUID: [[TranscriptSegment]]] = [:]
    private let limit: Int

    init(limit: Int = 50) {
        precondition(limit > 0)
        self.limit = limit
    }

    func canUndo(_ id: UUID) -> Bool { !(undoSteps[id] ?? []).isEmpty }
    func canRedo(_ id: UUID) -> Bool { !(redoSteps[id] ?? []).isEmpty }

    mutating func recordEdit(previous: [TranscriptSegment], for id: UUID) {
        Self.push(previous, onto: &undoSteps, for: id, limit: limit)
        redoSteps.removeValue(forKey: id)
    }

    mutating func undo(current: [TranscriptSegment], for id: UUID) -> [TranscriptSegment]? {
        guard var steps = undoSteps[id], let previous = steps.popLast() else { return nil }
        undoSteps[id] = steps
        Self.push(current, onto: &redoSteps, for: id, limit: limit)
        return previous
    }

    mutating func redo(current: [TranscriptSegment], for id: UUID) -> [TranscriptSegment]? {
        guard var steps = redoSteps[id], let next = steps.popLast() else { return nil }
        redoSteps[id] = steps
        Self.push(current, onto: &undoSteps, for: id, limit: limit)
        return next
    }

    mutating func remove(_ id: UUID) {
        undoSteps.removeValue(forKey: id)
        redoSteps.removeValue(forKey: id)
    }

    private static func push(_ segments: [TranscriptSegment], onto history: inout [UUID: [[TranscriptSegment]]], for id: UUID, limit: Int) {
        var steps = history[id] ?? []
        steps.append(segments)
        if steps.count > limit { steps.removeFirst(steps.count - limit) }
        history[id] = steps
    }
}
