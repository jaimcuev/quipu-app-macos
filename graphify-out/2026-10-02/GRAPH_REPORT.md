# Graph Report - Quipu  (2026-09-30)

## Corpus Check
- 43 files · ~41,963 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 5 file(s) not represented in the graph (top: (none) 1, .pbxproj 1, .xcworkspacedata 1)

## Summary
- 936 nodes · 2425 edges · 48 communities (43 shown, 5 thin omitted)
- Extraction: 86% EXTRACTED · 14% INFERRED · 0% AMBIGUOUS · INFERRED: 337 edges (avg confidence: 0.82)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `c78714ae`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- ContentView.swift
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
- TranscriptSourceMode
- SystemAudioStreamOutput
- Foundation
- .analyzeSynchronously
- MeetingModels.swift
- String
- ReportContent
- ReportTemplate
- SessionRow
- ReportExportService
- .schemaData
- QuipuUITests
- MeetingSession
- .stopRecording
- PreferencesView.swift
- SourceState
- MeetingApplicationAdapter contract
- Claude CLI report generation
- View
- .body
- AudioPreparationService
- MeetingAnalysisProvider
- Sendable
- RecordingControl
- MeetingAnalysisService
- String
- ServiceProtocols.swift
- ReportPromptKit
- .encode
- ContentView
- .body
- .diarizeLocally
- MeetingRepository
- Status
- LocalizedError
- CodexCLIMeetingAnalysisService

## God Nodes (most connected - your core abstractions)
1. `AppModel` - 146 edges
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
- `.sourceSessions` --references--> `AppModel`  [INFERRED]
  Quipu/ContentView.swift → Quipu/ViewModels/AppModel.swift

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Meeting context adapter layering (Accessibility -> Adapter contract -> Teams impl -> Monitor)** — readme_accessibilitysnapshotreader, readme_meetingapplicationadapter, readme_teamsaccessibilityadapter, readme_meetingcontextmonitor [EXTRACTED 1.00]
- **graphify core build pipeline (detect -> extract -> build/cluster)** — codex_skills_graphify_skill_step2_detect_files, codex_skills_graphify_skill_step3_extraction, codex_skills_graphify_skill_step4_build_graph, codex_skills_graphify_skill_step5_label_communities [INFERRED 0.75]

## Communities (48 total, 5 thin omitted)

### Community 0 - "ContentView.swift"
Cohesion: 0.16
Nodes (15): EditProjectSheet, .body, EmptyStateView, .body, NewProjectSheet, .body, ProjectContextProviderSheet, RecordingActivityBanner (+7 more)

### Community 1 - "MeetingProject"
Cohesion: 0.08
Nodes (29): ProjectContextDocumentView, .body, .sourceSessions, ProjectContextSectionsSheet, .body, .selectedHistoryDocument, Array, CodingKeys (+21 more)

### Community 2 - "CodingKeys"
Cohesion: 0.11
Nodes (18): CodingKeys, commitments, date, decisions, duration, engine, executiveSummary, id (+10 more)

### Community 3 - "LocalMeetingRepository"
Cohesion: 0.09
Nodes (25): JSONDecoder, JSONEncoder, Quipu, LocalMeetingRepository, RepositoryError, encodingFailed, .errorDescription, Bool (+17 more)

### Community 4 - "LocalRuntimeStatus"
Cohesion: 0.08
Nodes (26): Equatable, Int32, KeychainService, String, AIProviderState, checking, loggedOut, missing (+18 more)

### Community 5 - "MicrophoneCaptureService"
Cohesion: 0.14
Nodes (11): AnyObject, AVAudioFile, AVAudioPCMBuffer, MicrophoneCaptureService, .isMuted, Bool, Float, URL (+3 more)

### Community 6 - "String"
Cohesion: 0.36
Nodes (9): CodingKey, Decodable, CodingKeys, lastMessage, Envelope, String, Timestamps, WhisperOutput (+1 more)

### Community 7 - "graphify skill (/graphify)"
Cohesion: 0.05
Nodes (48): Quipu AGENTS.md graphify project rules, /graphify add <url>, --watch (debounced auto-rebuild), Token reduction benchmark, FalkorDB export/push, MCP stdio server (--mcp), Neo4j export/push, Wiki export (--wiki) (+40 more)

### Community 8 - "SessionFilter"
Cohesion: 0.10
Nodes (22): CaseIterable, ProjectWorkspacePage, current, history, .id, .symbol, .title, SessionFilter (+14 more)

### Community 9 - ".transcribeSource"
Cohesion: 0.17
Nodes (12): LocalWhisperError, conversionFailed, .errorDescription, incompleteModel, invalidOutput, missingExecutable, missingModel, noAudio (+4 more)

### Community 10 - "MeetingReport"
Cohesion: 0.30
Nodes (8): MeetingReport, .commitments, .decisions, .executiveSummary, .nextSteps, .risks, .tasks, .topics

### Community 11 - "AppModel"
Cohesion: 0.09
Nodes (17): AppModel, .analysisProvider, .elapsed, .isBusy, .isFailure, .isRecording, .microphonePermissionGranted, .screenPermissionGranted (+9 more)

### Community 12 - "TranscriptSourceMode"
Cohesion: 0.11
Nodes (18): TranscriptSourceMode, both, bothDeduplicated, .detail, .id, microphoneOnly, systemOnly, .title (+10 more)

### Community 13 - "SystemAudioStreamOutput"
Cohesion: 0.10
Nodes (22): AVAssetWriter, AVAssetWriterInput, CMSampleBuffer, NSObject, CaptureError, displayUnavailable, .errorDescription, microphoneUnavailable (+14 more)

### Community 14 - "Foundation"
Cohesion: 0.13
Nodes (11): Accelerate, AppKit, AVFoundation, Combine, CoreGraphics, Foundation, os, ReportTemplateStore (+3 more)

### Community 15 - ".analyzeSynchronously"
Cohesion: 0.21
Nodes (10): escaping, Any, Process, ProcessCancellationToken, .wasCancelled, runCancellable(), Bool, ClaudeCLIMeetingAnalysisService (+2 more)

### Community 16 - "MeetingModels.swift"
Cohesion: 0.11
Nodes (23): Codable, Hashable, AudioFileValidation, AudioFileValidationStatus, empty, .isUsable, .label, missing (+15 more)

### Community 17 - "String"
Cohesion: 0.17
Nodes (13): ReportSectionContent, ReportSectionKind, list, text, AudioContent, .body, AudioFileRow, .body (+5 more)

### Community 18 - "ReportContent"
Cohesion: 0.06
Nodes (44): ProcessingStage, generatingReport, identifyingSpeakers, .label, preparingSources, transcribing, MergeRecordingPickerSheet, .body (+36 more)

### Community 19 - "ReportTemplate"
Cohesion: 0.18
Nodes (7): .body, ReportSectionSpec, ReportTemplate, Bool, Decoder, Set, .body

### Community 20 - "SessionRow"
Cohesion: 0.40
Nodes (5): SessionRow, .body, .statusColor, .statusIcon, Color

### Community 21 - "ReportExportService"
Cohesion: 0.27
Nodes (4): ReportExportService, String, URL, UTType

### Community 22 - ".schemaData"
Cohesion: 0.40
Nodes (3): Data, Bool, Data

### Community 23 - "QuipuUITests"
Cohesion: 0.25
Nodes (3): QuipuUITests, XCTest, XCTestCase

### Community 24 - "MeetingSession"
Cohesion: 0.25
Nodes (11): Identifiable, MeetingReportRecord, MeetingSession, .reportRecords, RecordingPart, Date, Int, UUID (+3 more)

### Community 25 - ".stopRecording"
Cohesion: 0.21
Nodes (11): ObservableObject, .body, AudioLevelMonitor, AudioLevels, CaptureSource, microphone, systemAudio, RecordingAudioLevels (+3 more)

### Community 26 - "PreferencesView.swift"
Cohesion: 0.06
Nodes (48): Content, BobAPIKeyField, .body, GeneralSettingsView, .body, .needsLocalSetup, HFTokenField, .body (+40 more)

### Community 27 - "SourceState"
Cohesion: 0.29
Nodes (7): SourceState, failed, inactive, muted, recording, requestingPermission, unavailable

### Community 28 - "MeetingApplicationAdapter contract"
Cohesion: 0.50
Nodes (4): AccessibilitySnapshotReader, MeetingApplicationAdapter contract, MeetingContextMonitor, TeamsAccessibilityAdapter

### Community 30 - "View"
Cohesion: 0.14
Nodes (23): View, PermissionRow, .body, PermissionsSummary, .body, RecordingReadinessBanner, .body, RecordingSheetHeader (+15 more)

### Community 31 - ".body"
Cohesion: 0.22
Nodes (11): .body, ProjectSidebar, .body, ProjectSidebarSelection, allMeetings, project, ProjectWorkspaceView, RecordingPrivacyBanner (+3 more)

### Community 32 - "AudioPreparationService"
Cohesion: 0.12
Nodes (13): AudioMergeService, MergeError, .errorDescription, noSources, String, URL, AudioPreparationService, PreparationError (+5 more)

### Community 33 - "MeetingAnalysisProvider"
Cohesion: 0.19
Nodes (7): MeetingAnalysisProvider, bob, claude, codex, .id, .name, Self

### Community 34 - "Sendable"
Cohesion: 0.16
Nodes (13): MeetingTranscript, .plainText, SpeakerActivityEvent, Double, TimeInterval, .clock, .srtTimestamp, .timestamp (+5 more)

### Community 35 - "RecordingControl"
Cohesion: 0.17
Nodes (11): App, RecordingControl, .body, QuipuApp, .body, RecordingElapsedTimer, MenuBarView, RecordingElapsedLabel (+3 more)

### Community 36 - "MeetingAnalysisService"
Cohesion: 0.20
Nodes (9): BobError, .errorDescription, invalidResponse, missingAPIKey, missingExecutable, unavailable, BobShellMeetingAnalysisService, Any (+1 more)

### Community 37 - "String"
Cohesion: 0.18
Nodes (4): Error, String, URL, .body

### Community 38 - "ServiceProtocols.swift"
Cohesion: 0.25
Nodes (5): AudioCaptureStatus, CalendarMeetingProvider, SpeakerDiarizationService, Date, URL

### Community 41 - "ContentView"
Cohesion: 0.20
Nodes (10): ContentView, .alertBinding, .deletionConfirmationBinding, .filteredSessions, .projectSelection, .projectSessions, .sessionListEmptyState, .sessionSelection (+2 more)

### Community 43 - ".diarizeLocally"
Cohesion: 0.22
Nodes (10): DiarizationTurn, LocalPyannoteDiarizationService, .scriptURL, Double, Int, String, URL, DiarizationResult (+2 more)

### Community 46 - "Status"
Cohesion: 0.29
Nodes (7): Status, completed, failed, .label, processing, readyToProcess, recording

### Community 48 - "LocalizedError"
Cohesion: 0.15
Nodes (12): LocalizedError, ProcessTimeoutError, .errorDescription, timedOut, String, ClaudeError, .errorDescription, invalidResponse (+4 more)

### Community 50 - "CodexCLIMeetingAnalysisService"
Cohesion: 0.29
Nodes (6): CodexCLIMeetingAnalysisService, CodexError, .errorDescription, invalidResponse, missingExecutable, unavailable

## Knowledge Gaps
- **232 isolated node(s):** `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection`, `allMeetings`, `current` (+227 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 311 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **5 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AppModel` connect `AppModel` to `ContentView.swift`, `MeetingProject`, `LocalMeetingRepository`, `LocalRuntimeStatus`, `MicrophoneCaptureService`, `SessionFilter`, `TranscriptSourceMode`, `Foundation`, `ReportContent`, `ReportTemplate`, `ReportExportService`, `MeetingSession`, `.stopRecording`, `PreferencesView.swift`, `View`, `.body`, `AudioPreparationService`, `MeetingAnalysisProvider`, `Sendable`, `RecordingControl`, `MeetingAnalysisService`, `String`, `ServiceProtocols.swift`, `ContentView`, `.body`, `MeetingRepository`, `LocalizedError`?**
  _High betweenness centrality (0.238) - this node is a cross-community bridge._
- **Why does `MeetingSession` connect `MeetingSession` to `ContentView.swift`, `MeetingProject`, `LocalMeetingRepository`, `SessionFilter`, `MeetingReport`, `AppModel`, `TranscriptSourceMode`, `.analyzeSynchronously`, `MeetingModels.swift`, `String`, `ReportContent`, `ReportTemplate`, `SessionRow`, `ReportExportService`, `.stopRecording`, `.body`, `MeetingAnalysisProvider`, `Sendable`, `String`, `ContentView`, `.body`, `MeetingRepository`, `Status`, `CodexCLIMeetingAnalysisService`?**
  _High betweenness centrality (0.160) - this node is a cross-community bridge._
- **Why does `View` connect `View` to `ContentView.swift`, `MeetingProject`, `RecordingControl`, `SessionFilter`, `ContentView`, `.body`, `TranscriptSourceMode`, `String`, `ReportContent`, `SessionRow`, `MeetingSession`, `PreferencesView.swift`, `.body`?**
  _High betweenness centrality (0.060) - this node is a cross-community bridge._
- **Are the 28 inferred relationships involving `AppModel` (e.g. with `.projectSelection` and `.projectSessions`) actually correct?**
  _`AppModel` has 28 INFERRED edges - model-reasoned connections that need verification._
- **Are the 11 inferred relationships involving `MeetingSession` (e.g. with `.filteredSessions` and `.body`) actually correct?**
  _`MeetingSession` has 11 INFERRED edges - model-reasoned connections that need verification._
- **What connects `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection` to the rest of the system?**
  _232 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `MeetingProject` be split into smaller, more focused modules?**
  _Cohesion score 0.07575757575757576 - nodes in this community are weakly interconnected._