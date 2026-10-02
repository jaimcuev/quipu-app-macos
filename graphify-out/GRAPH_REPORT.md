# Graph Report - Quipu  (2026-10-02)

## Corpus Check
- 44 files · ~43,914 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 5 file(s) not represented in the graph (top: (none) 1, .pbxproj 1, .xcworkspacedata 1)

## Summary
- 965 nodes · 2495 edges · 47 communities (44 shown, 3 thin omitted)
- Extraction: 86% EXTRACTED · 14% INFERRED · 0% AMBIGUOUS · INFERRED: 340 edges (avg confidence: 0.82)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `3a254bc4`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- View
- MeetingProject
- CodingKeys
- LocalMeetingRepository
- RuntimeDiagnosticsService
- MicrophoneCaptureService
- String
- graphify skill (/graphify)
- SessionFilter
- .transcribeSource
- MeetingReport
- AppModel
- TranscriptSourceMode
- SystemAudioStreamOutput
- Foundation
- .analyzeSynchronously
- MeetingModels.swift
- String
- ReportContent
- Sendable
- SessionRow
- ReportExportService
- SpeakerDiarizationStatus
- QuipuUITests
- MeetingSession
- .stopRecording
- PreferencesView.swift
- AudioCaptureService
- MeetingApplicationAdapter contract
- Claude CLI report generation
- RuntimeSummary
- .body
- AudioPreparationService
- MeetingAnalysisProvider
- MeetingTranscript
- .body
- LocalizedError
- String
- Void
- LocalWhisperError
- .encode
- ContentView
- .body
- .diarizeLocally
- MeetingRepository
- Status
- ClaudeError

## God Nodes (most connected - your core abstractions)
1. `AppModel` - 150 edges
2. `MeetingSession` - 109 edges
3. `MeetingTranscript` - 45 edges
4. `ReportTemplate` - 42 edges
5. `MeetingProject` - 36 edges
6. `LocalMeetingRepository` - 36 edges
7. `.body` - 35 edges
8. `MeetingReport` - 34 edges
9. `TimeInterval` - 33 edges
10. `MeetingReportRecord` - 32 edges

## Surprising Connections (you probably didn't know these)
- `--watch (debounced auto-rebuild)` --semantically_similar_to--> `ActivityBasedSpeakerAttributionService`  [INFERRED] [semantically similar]
  .codex/skills/graphify/references/add-watch.md → README.md
- `Native CLAUDE.md integration (graphify claude install)` --conceptually_related_to--> `Quipu AGENTS.md graphify project rules`  [INFERRED]
  .codex/skills/graphify/references/hooks.md → AGENTS.md
- `.projectSessions` --references--> `AppModel`  [INFERRED]
  Quipu/ContentView.swift → Quipu/ViewModels/AppModel.swift
- `.projectSelection` --references--> `AppModel`  [INFERRED]
  Quipu/ContentView.swift → Quipu/ViewModels/AppModel.swift
- `.selectedSession` --references--> `MeetingSession`  [INFERRED]
  Quipu/ViewModels/AppModel.swift → Quipu/Models/MeetingModels.swift

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Meeting context adapter layering (Accessibility -> Adapter contract -> Teams impl -> Monitor)** — readme_accessibilitysnapshotreader, readme_meetingapplicationadapter, readme_teamsaccessibilityadapter, readme_meetingcontextmonitor [EXTRACTED 1.00]
- **graphify core build pipeline (detect -> extract -> build/cluster)** — codex_skills_graphify_skill_step2_detect_files, codex_skills_graphify_skill_step3_extraction, codex_skills_graphify_skill_step4_build_graph, codex_skills_graphify_skill_step5_label_communities [INFERRED 0.75]

## Communities (47 total, 3 thin omitted)

### Community 0 - "View"
Cohesion: 0.16
Nodes (15): EmptyStateView, .body, NewProjectSheet, .body, ProjectContextDocumentView, .body, RecordingActivityBanner, .body (+7 more)

### Community 1 - "MeetingProject"
Cohesion: 0.21
Nodes (9): ProjectContextSectionsSheet, ProjectWorkspaceView, .body, .selectedHistoryDocument, MeetingProject, Bool, Decoder, String (+1 more)

### Community 2 - "CodingKeys"
Cohesion: 0.07
Nodes (28): CodingKeys, commitments, date, decisions, duration, engine, executiveSummary, id (+20 more)

### Community 3 - "LocalMeetingRepository"
Cohesion: 0.10
Nodes (22): JSONDecoder, JSONEncoder, Quipu, LocalMeetingRepository, Bool, Data, FileManager, URL (+14 more)

### Community 4 - "RuntimeDiagnosticsService"
Cohesion: 0.08
Nodes (26): Equatable, Int32, KeychainService, String, AIProviderState, checking, loggedOut, missing (+18 more)

### Community 5 - "MicrophoneCaptureService"
Cohesion: 0.08
Nodes (25): AVAudioFormat, AVAudioFramePosition, CMAudioFormatDescription, FragmentedAudioWriter, Any, AVAssetWriter, AVAssetWriterInput, AVAudioPCMBuffer (+17 more)

### Community 6 - "String"
Cohesion: 0.27
Nodes (10): CodingKey, Decodable, CodingKeys, lastMessage, Envelope, Any, String, Timestamps (+2 more)

### Community 7 - "graphify skill (/graphify)"
Cohesion: 0.05
Nodes (48): Quipu AGENTS.md graphify project rules, /graphify add <url>, --watch (debounced auto-rebuild), Token reduction benchmark, FalkorDB export/push, MCP stdio server (--mcp), Neo4j export/push, Wiki export (--wiki) (+40 more)

### Community 8 - "SessionFilter"
Cohesion: 0.10
Nodes (22): CaseIterable, ProjectWorkspacePage, current, history, .id, .symbol, .title, SessionFilter (+14 more)

### Community 9 - ".transcribeSource"
Cohesion: 0.30
Nodes (4): processFailed, LocalWhisperTranscriptionService, PassthroughDiarizationService, URL

### Community 10 - "MeetingReport"
Cohesion: 0.24
Nodes (12): Hashable, MeetingReport, .commitments, .decisions, .executiveSummary, .nextSteps, .risks, .tasks (+4 more)

### Community 11 - "AppModel"
Cohesion: 0.09
Nodes (20): ObservableObject, .sourceSessions, AppModel, .analysisProvider, .elapsed, .isBusy, .isFailure, .isRecording (+12 more)

### Community 12 - "TranscriptSourceMode"
Cohesion: 0.11
Nodes (18): TranscriptSourceMode, both, bothDeduplicated, .detail, .id, microphoneOnly, systemOnly, .title (+10 more)

### Community 13 - "SystemAudioStreamOutput"
Cohesion: 0.14
Nodes (16): CMSampleBuffer, NSObject, AVAssetWriter, AVAssetWriterInput, Bool, Error, Float, String (+8 more)

### Community 14 - "Foundation"
Cohesion: 0.07
Nodes (19): Accelerate, AppKit, AVFoundation, Combine, CoreGraphics, Foundation, os, Array (+11 more)

### Community 15 - ".analyzeSynchronously"
Cohesion: 0.18
Nodes (12): escaping, Process, ProcessCancellationToken, .wasCancelled, ProcessTimeoutError, .errorDescription, timedOut, runCancellable() (+4 more)

### Community 16 - "MeetingModels.swift"
Cohesion: 0.14
Nodes (13): AudioFileValidation, AudioFileValidationStatus, empty, .isUsable, .label, missing, unreadable, valid (+5 more)

### Community 17 - "String"
Cohesion: 0.17
Nodes (11): .body, ReportSectionKind, list, text, ReportSectionSpec, Any, Set, Data (+3 more)

### Community 18 - "ReportContent"
Cohesion: 0.05
Nodes (51): ProcessingStage, generatingReport, identifyingSpeakers, .label, preparingSources, transcribing, AudioContent, .body (+43 more)

### Community 19 - "Sendable"
Cohesion: 0.18
Nodes (7): ReportTemplate, BobShellMeetingAnalysisService, ClaudeCLIMeetingAnalysisService, CodexCLIMeetingAnalysisService, MeetingAnalysisService, .body, Sendable

### Community 20 - "SessionRow"
Cohesion: 0.40
Nodes (5): SessionRow, .body, .statusColor, .statusIcon, Color

### Community 21 - "ReportExportService"
Cohesion: 0.27
Nodes (4): ReportExportService, String, URL, UTType

### Community 22 - "SpeakerDiarizationStatus"
Cohesion: 0.18
Nodes (10): SpeakerDiarizationStatus, applied, failed, .isSuccessful, .label, noSpeakersDetected, notNeeded, unavailable (+2 more)

### Community 23 - "QuipuUITests"
Cohesion: 0.25
Nodes (3): QuipuUITests, XCTest, XCTestCase

### Community 24 - "MeetingSession"
Cohesion: 0.25
Nodes (11): Identifiable, MeetingReportRecord, MeetingSession, .reportRecords, RecordingPart, Date, Int, UUID (+3 more)

### Community 25 - ".stopRecording"
Cohesion: 0.23
Nodes (10): .body, AudioLevelMonitor, AudioLevels, CaptureSource, microphone, systemAudio, RecordingAudioLevels, Snapshot (+2 more)

### Community 26 - "PreferencesView.swift"
Cohesion: 0.06
Nodes (48): Content, BobAPIKeyField, .body, GeneralSettingsView, .body, .needsLocalSetup, HFTokenField, .body (+40 more)

### Community 27 - "AudioCaptureService"
Cohesion: 0.11
Nodes (14): AnyObject, AudioCaptureService, AudioCaptureStatus, CalendarMeetingProvider, SourceState, failed, inactive, .label (+6 more)

### Community 28 - "MeetingApplicationAdapter contract"
Cohesion: 0.50
Nodes (4): AccessibilitySnapshotReader, MeetingApplicationAdapter contract, MeetingContextMonitor, TeamsAccessibilityAdapter

### Community 30 - "RuntimeSummary"
Cohesion: 0.13
Nodes (22): PermissionRow, .body, PermissionsSummary, .body, RecordingReadinessBanner, .body, RecordingSheetHeader, .body (+14 more)

### Community 31 - ".body"
Cohesion: 0.31
Nodes (5): .body, ProjectSidebar, .body, project, Int

### Community 32 - "AudioPreparationService"
Cohesion: 0.12
Nodes (13): AudioMergeService, MergeError, .errorDescription, noSources, String, URL, AudioPreparationService, PreparationError (+5 more)

### Community 33 - "MeetingAnalysisProvider"
Cohesion: 0.17
Nodes (8): MeetingAnalysisProvider, bob, claude, codex, .id, .name, Self, .body

### Community 34 - "MeetingTranscript"
Cohesion: 0.16
Nodes (13): Codable, MeetingTranscript, .plainText, SpeakerActivityEvent, Double, TimeInterval, .clock, .srtTimestamp (+5 more)

### Community 35 - ".body"
Cohesion: 0.18
Nodes (9): App, QuipuApp, .body, MenuBarView, .body, RecordingElapsedLabel, .body, Scene (+1 more)

### Community 36 - "LocalizedError"
Cohesion: 0.11
Nodes (19): LocalizedError, RepositoryError, encodingFailed, .errorDescription, String, BobError, .errorDescription, invalidResponse (+11 more)

### Community 37 - "String"
Cohesion: 0.16
Nodes (5): Error, FileManager, String, URL, .speakerLabel

### Community 38 - "Void"
Cohesion: 0.27
Nodes (6): EditProjectSheet, .body, ProjectContextProviderSheet, RenameSessionSheet, .body, Void

### Community 39 - "LocalWhisperError"
Cohesion: 0.25
Nodes (8): LocalWhisperError, conversionFailed, .errorDescription, incompleteModel, invalidOutput, missingExecutable, missingModel, noAudio

### Community 41 - "ContentView"
Cohesion: 0.17
Nodes (14): ContentView, .alertBinding, .deletionConfirmationBinding, .filteredSessions, .projectSelection, .projectSessions, .sessionListEmptyState, .sessionSelection (+6 more)

### Community 43 - ".diarizeLocally"
Cohesion: 0.23
Nodes (10): DiarizationTurn, LocalPyannoteDiarizationService, .scriptURL, Double, Int, String, URL, DiarizationResult (+2 more)

### Community 44 - "MeetingRepository"
Cohesion: 0.32
Nodes (3): MeetingRepository, URL, UUID

### Community 46 - "Status"
Cohesion: 0.29
Nodes (7): Status, completed, failed, .label, processing, readyToProcess, recording

### Community 48 - "ClaudeError"
Cohesion: 0.50
Nodes (4): ClaudeError, .errorDescription, invalidResponse, missingExecutable

## Knowledge Gaps
- **232 isolated node(s):** `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection`, `allMeetings`, `current` (+227 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 319 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **3 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AppModel` connect `AppModel` to `View`, `MeetingProject`, `LocalMeetingRepository`, `RuntimeDiagnosticsService`, `SessionFilter`, `MeetingReport`, `TranscriptSourceMode`, `Foundation`, `String`, `ReportContent`, `Sendable`, `ReportExportService`, `MeetingSession`, `.stopRecording`, `PreferencesView.swift`, `AudioCaptureService`, `RuntimeSummary`, `.body`, `AudioPreparationService`, `MeetingAnalysisProvider`, `MeetingTranscript`, `.body`, `LocalizedError`, `String`, `ContentView`, `.body`, `MeetingRepository`?**
  _High betweenness centrality (0.238) - this node is a cross-community bridge._
- **Why does `MeetingSession` connect `MeetingSession` to `View`, `MeetingProject`, `LocalMeetingRepository`, `SessionFilter`, `MeetingReport`, `AppModel`, `TranscriptSourceMode`, `.analyzeSynchronously`, `MeetingModels.swift`, `String`, `ReportContent`, `Sendable`, `SessionRow`, `ReportExportService`, `SpeakerDiarizationStatus`, `.stopRecording`, `.body`, `MeetingAnalysisProvider`, `MeetingTranscript`, `String`, `Void`, `ContentView`, `.body`, `MeetingRepository`, `Status`?**
  _High betweenness centrality (0.158) - this node is a cross-community bridge._
- **Why does `View` connect `View` to `MeetingProject`, `.body`, `Void`, `SessionFilter`, `ContentView`, `.body`, `TranscriptSourceMode`, `ReportContent`, `SessionRow`, `MeetingSession`, `PreferencesView.swift`, `RuntimeSummary`, `.body`?**
  _High betweenness centrality (0.057) - this node is a cross-community bridge._
- **Are the 28 inferred relationships involving `AppModel` (e.g. with `.projectSelection` and `.projectSessions`) actually correct?**
  _`AppModel` has 28 INFERRED edges - model-reasoned connections that need verification._
- **Are the 11 inferred relationships involving `MeetingSession` (e.g. with `.filteredSessions` and `.body`) actually correct?**
  _`MeetingSession` has 11 INFERRED edges - model-reasoned connections that need verification._
- **What connects `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection` to the rest of the system?**
  _232 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `CodingKeys` be split into smaller, more focused modules?**
  _Cohesion score 0.06878306878306878 - nodes in this community are weakly interconnected._