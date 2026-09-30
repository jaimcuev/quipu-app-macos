# Graph Report - Quipu  (2026-09-29)

## Corpus Check
- 41 files · ~39,868 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 5 file(s) not represented in the graph (top: (none) 1, .pbxproj 1, .xcworkspacedata 1)

## Summary
- 881 nodes · 2245 edges · 42 communities (41 shown, 1 thin omitted)
- Extraction: 87% EXTRACTED · 13% INFERRED · 0% AMBIGUOUS · INFERRED: 297 edges (avg confidence: 0.81)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `1d00ce95`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- String
- MeetingProject
- CodingKeys
- LocalMeetingRepository
- LocalRuntimeStatus
- MicrophoneCaptureService
- String
- graphify skill (/graphify)
- SessionFilter
- .transcribeSource
- MeetingReport
- AppModel
- Sendable
- SystemAudioStreamOutput
- View
- .analyzeSynchronously
- String
- MeetingReportRecord
- MeetingTranscript
- MeetingAnalysisProvider
- SessionRow
- ReportExportService
- CodexCLIMeetingAnalysisService
- QuipuUITests
- TimeInterval
- .init
- ReportTemplate
- AudioFileRow
- MeetingApplicationAdapter contract
- Claude CLI report generation
- RuntimeSummary
- SpeakerDiarizationStatus
- LocalizedError
- CaptureError
- ReportTemplatePickerSheet
- TranscriptSegmentRow
- BobError
- ProcessingStage
- SessionDetailView.swift
- ProcessTimeoutError
- .body
- Foundation

## God Nodes (most connected - your core abstractions)
1. `AppModel` - 137 edges
2. `MeetingSession` - 103 edges
3. `MeetingTranscript` - 44 edges
4. `ReportTemplate` - 42 edges
5. `MeetingProject` - 36 edges
6. `LocalMeetingRepository` - 35 edges
7. `MeetingReport` - 34 edges
8. `MeetingReportRecord` - 32 edges
9. `TimeInterval` - 31 edges
10. `.body` - 31 edges

## Surprising Connections (you probably didn't know these)
- `--watch (debounced auto-rebuild)` --semantically_similar_to--> `ActivityBasedSpeakerAttributionService`  [INFERRED] [semantically similar]
  .codex/skills/graphify/references/add-watch.md → README.md
- `Native CLAUDE.md integration (graphify claude install)` --conceptually_related_to--> `Quipu AGENTS.md graphify project rules`  [INFERRED]
  .codex/skills/graphify/references/hooks.md → AGENTS.md
- `.projectSessions` --references--> `AppModel`  [INFERRED]
  Quipu/ContentView.swift → Quipu/ViewModels/AppModel.swift
- `.sourceSessions` --references--> `AppModel`  [INFERRED]
  Quipu/ContentView.swift → Quipu/ViewModels/AppModel.swift
- `StubCaptureService` --inherits--> `AudioCaptureService`  [EXTRACTED]
  QuipuTests/QuipuTests.swift → Quipu/Services/ServiceProtocols.swift

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Meeting context adapter layering (Accessibility -> Adapter contract -> Teams impl -> Monitor)** — readme_accessibilitysnapshotreader, readme_meetingapplicationadapter, readme_teamsaccessibilityadapter, readme_meetingcontextmonitor [EXTRACTED 1.00]
- **graphify core build pipeline (detect -> extract -> build/cluster)** — codex_skills_graphify_skill_step2_detect_files, codex_skills_graphify_skill_step3_extraction, codex_skills_graphify_skill_step4_build_graph, codex_skills_graphify_skill_step5_label_communities [INFERRED 0.75]

## Communities (42 total, 1 thin omitted)

### Community 0 - "String"
Cohesion: 0.16
Nodes (12): EditProjectSheet, .body, NewProjectSheet, .body, ProjectContextProviderSheet, .body, ProjectWorkspaceView, .body (+4 more)

### Community 1 - "MeetingProject"
Cohesion: 0.08
Nodes (29): Identifiable, ProjectContextSectionsSheet, .body, .selectedHistoryDocument, ReportSectionSpec, Set, Array, CodingKeys (+21 more)

### Community 2 - "CodingKeys"
Cohesion: 0.11
Nodes (18): CodingKeys, commitments, date, decisions, duration, engine, executiveSummary, id (+10 more)

### Community 3 - "LocalMeetingRepository"
Cohesion: 0.10
Nodes (19): JSONDecoder, JSONEncoder, Quipu, LocalMeetingRepository, Bool, Data, FileManager, URL (+11 more)

### Community 4 - "LocalRuntimeStatus"
Cohesion: 0.08
Nodes (28): Equatable, Int32, KeychainService, String, AIProviderState, checking, loggedOut, missing (+20 more)

### Community 5 - "MicrophoneCaptureService"
Cohesion: 0.15
Nodes (10): AnyObject, AVAudioFile, AVAudioPCMBuffer, MicrophoneCaptureService, Bool, Float, URL, Void (+2 more)

### Community 6 - "String"
Cohesion: 0.24
Nodes (9): CodingKey, Decodable, CodingKeys, lastMessage, Envelope, String, Timestamps, WhisperOutput (+1 more)

### Community 7 - "graphify skill (/graphify)"
Cohesion: 0.05
Nodes (48): Quipu AGENTS.md graphify project rules, /graphify add <url>, --watch (debounced auto-rebuild), Token reduction benchmark, FalkorDB export/push, MCP stdio server (--mcp), Neo4j export/push, Wiki export (--wiki) (+40 more)

### Community 8 - "SessionFilter"
Cohesion: 0.14
Nodes (14): ProjectWorkspacePage, current, history, .id, .symbol, .title, SessionFilter, active (+6 more)

### Community 9 - ".transcribeSource"
Cohesion: 0.21
Nodes (11): LocalWhisperError, conversionFailed, .errorDescription, incompleteModel, invalidOutput, missingExecutable, missingModel, noAudio (+3 more)

### Community 10 - "MeetingReport"
Cohesion: 0.21
Nodes (10): Encoder, MeetingReport, .commitments, .decisions, .executiveSummary, .nextSteps, .risks, .tasks (+2 more)

### Community 11 - "AppModel"
Cohesion: 0.06
Nodes (40): App, MeetingSession, QuipuApp, .body, MeetingRepository, UUID, AppModel, .analysisProvider (+32 more)

### Community 12 - "Sendable"
Cohesion: 0.12
Nodes (18): MeetingProcessingPipeline, MeetingProcessingResult, Int, String, URL, Void, PassthroughDiarizationService, AudioCaptureStatus (+10 more)

### Community 13 - "SystemAudioStreamOutput"
Cohesion: 0.14
Nodes (15): AVAssetWriter, AVAssetWriterInput, CMSampleBuffer, NSObject, Bool, Error, Float, URL (+7 more)

### Community 14 - "View"
Cohesion: 0.13
Nodes (19): ObservableObject, EmptyStateView, .body, ProjectContextDocumentView, .body, .sourceSessions, RecordingActivityBanner, .body (+11 more)

### Community 15 - ".analyzeSynchronously"
Cohesion: 0.22
Nodes (8): escaping, Process, ProcessCancellationToken, .wasCancelled, runCancellable(), Bool, unavailable, T

### Community 16 - "String"
Cohesion: 0.12
Nodes (24): Codable, Hashable, AudioFileValidation, AudioFileValidationStatus, empty, .isUsable, .label, missing (+16 more)

### Community 17 - "MeetingReportRecord"
Cohesion: 0.23
Nodes (11): MeetingReportRecord, .reportRecords, ReportContent, .failureMessage, .hasRecoverableAudio, .reportGroups, .reportSelection, .selectedGroup (+3 more)

### Community 18 - "MeetingTranscript"
Cohesion: 0.23
Nodes (11): MeetingTranscript, .plainText, TranscriptSegment, Int, Never, Task, TranscriptContent, .body (+3 more)

### Community 19 - "MeetingAnalysisProvider"
Cohesion: 0.15
Nodes (13): CaseIterable, MeetingAnalysisProvider, bob, claude, codex, .id, .name, Self (+5 more)

### Community 20 - "SessionRow"
Cohesion: 0.40
Nodes (5): SessionRow, .body, .statusColor, .statusIcon, Color

### Community 21 - "ReportExportService"
Cohesion: 0.23
Nodes (4): ReportExportService, String, URL, UTType

### Community 22 - "CodexCLIMeetingAnalysisService"
Cohesion: 0.22
Nodes (8): BobShellMeetingAnalysisService, ClaudeCLIMeetingAnalysisService, CodexCLIMeetingAnalysisService, Any, Data, Bool, Data, MeetingAnalysisService

### Community 23 - "QuipuUITests"
Cohesion: 0.25
Nodes (3): QuipuUITests, XCTest, XCTestCase

### Community 24 - "TimeInterval"
Cohesion: 0.24
Nodes (8): SpeakerActivityEvent, Double, TimeInterval, .clock, .srtTimestamp, .timestamp, ActivityBasedSpeakerAttributionService, String

### Community 25 - ".init"
Cohesion: 0.22
Nodes (8): Status, completed, failed, .label, processing, readyToProcess, recording, Int

### Community 26 - "ReportTemplate"
Cohesion: 0.05
Nodes (48): Content, ReportTemplate, ReportTemplateStore, BobAPIKeyField, GeneralSettingsView, .body, .needsLocalSetup, HFTokenField (+40 more)

### Community 27 - "AudioFileRow"
Cohesion: 0.25
Nodes (8): AudioFileRow, .body, .validationColor, .validationIcon, StatusBadge, .body, .color, Color

### Community 28 - "MeetingApplicationAdapter contract"
Cohesion: 0.50
Nodes (4): AccessibilitySnapshotReader, MeetingApplicationAdapter contract, MeetingContextMonitor, TeamsAccessibilityAdapter

### Community 30 - "RuntimeSummary"
Cohesion: 0.12
Nodes (22): PermissionRow, .body, PermissionsSummary, .body, RecordingReadinessBanner, .body, RecordingSheetHeader, .body (+14 more)

### Community 31 - "SpeakerDiarizationStatus"
Cohesion: 0.25
Nodes (8): SpeakerDiarizationStatus, applied, failed, .isSuccessful, .label, noSpeakersDetected, notNeeded, unavailable

### Community 32 - "LocalizedError"
Cohesion: 0.09
Nodes (22): LocalizedError, PreparationError, .errorDescription, noFrames, renderingFailed, String, RepositoryError, encodingFailed (+14 more)

### Community 33 - "CaptureError"
Cohesion: 0.29
Nodes (7): CaptureError, displayUnavailable, .errorDescription, microphoneUnavailable, screenRecordingDenied, writerFailed, String

### Community 34 - "ReportTemplatePickerSheet"
Cohesion: 0.43
Nodes (5): ReportTemplatePickerSheet, .body, Binding, Set, UUID

### Community 35 - "TranscriptSegmentRow"
Cohesion: 0.29
Nodes (7): Bool, TranscriptSegmentRow, .actionButtons, .body, .speakerColor, .speakerLabel, .transcriptText

### Community 36 - "BobError"
Cohesion: 0.33
Nodes (6): BobError, .errorDescription, invalidResponse, missingAPIKey, missingExecutable, unavailable

### Community 37 - "ProcessingStage"
Cohesion: 0.33
Nodes (6): ProcessingStage, generatingReport, identifyingSpeakers, .label, preparingSources, transcribing

### Community 38 - "SessionDetailView.swift"
Cohesion: 0.21
Nodes (9): AudioContent, .body, ProcessingStateView, .body, ReportSection, .body, SpeakerManagerSheet, .body (+1 more)

### Community 39 - "ProcessTimeoutError"
Cohesion: 0.50
Nodes (4): ProcessTimeoutError, .errorDescription, timedOut, String

### Community 41 - ".body"
Cohesion: 0.14
Nodes (15): ContentView, .alertBinding, .body, .deletionConfirmationBinding, .filteredSessions, .projectSelection, .projectSessions, .sessionListEmptyState (+7 more)

### Community 43 - "Foundation"
Cohesion: 0.06
Nodes (27): AppKit, AVFoundation, Combine, CoreGraphics, Foundation, os, AudioPreparationService, URL (+19 more)

## Knowledge Gaps
- **222 isolated node(s):** `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection`, `.projectSelection`, `current` (+217 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 303 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **1 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AppModel` connect `AppModel` to `String`, `MeetingProject`, `LocalMeetingRepository`, `LocalRuntimeStatus`, `MicrophoneCaptureService`, `Sendable`, `View`, `MeetingReportRecord`, `MeetingTranscript`, `MeetingAnalysisProvider`, `ReportExportService`, `CodexCLIMeetingAnalysisService`, `TimeInterval`, `ReportTemplate`, `RuntimeSummary`, `LocalizedError`, `ReportTemplatePickerSheet`, `ProcessingStage`, `.body`, `Foundation`?**
  _High betweenness centrality (0.236) - this node is a cross-community bridge._
- **Why does `MeetingSession` connect `AppModel` to `String`, `MeetingProject`, `LocalMeetingRepository`, `String`, `MeetingReport`, `Sendable`, `View`, `.analyzeSynchronously`, `String`, `MeetingReportRecord`, `MeetingTranscript`, `SessionRow`, `ReportExportService`, `TimeInterval`, `.init`, `ReportTemplate`, `AudioFileRow`, `SpeakerDiarizationStatus`, `SessionDetailView.swift`, `.body`?**
  _High betweenness centrality (0.164) - this node is a cross-community bridge._
- **Why does `View` connect `View` to `String`, `MeetingProject`, `ReportTemplatePickerSheet`, `TranscriptSegmentRow`, `SessionDetailView.swift`, `.body`, `AppModel`, `MeetingReportRecord`, `MeetingTranscript`, `SessionRow`, `ReportTemplate`, `AudioFileRow`, `RuntimeSummary`?**
  _High betweenness centrality (0.063) - this node is a cross-community bridge._
- **Are the 23 inferred relationships involving `AppModel` (e.g. with `.projectSessions` and `.sourceSessions`) actually correct?**
  _`AppModel` has 23 INFERRED edges - model-reasoned connections that need verification._
- **Are the 10 inferred relationships involving `MeetingSession` (e.g. with `.filteredSessions` and `.body`) actually correct?**
  _`MeetingSession` has 10 INFERRED edges - model-reasoned connections that need verification._
- **What connects `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection` to the rest of the system?**
  _222 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `MeetingProject` be split into smaller, more focused modules?**
  _Cohesion score 0.0824524312896406 - nodes in this community are weakly interconnected._