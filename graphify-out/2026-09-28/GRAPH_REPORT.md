# Graph Report - Quipu  (2026-09-28)

## Corpus Check
- 40 files · ~34,258 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 5 file(s) not represented in the graph (top: (none) 1, .pbxproj 1, .xcworkspacedata 1)

## Summary
- 763 nodes · 1867 edges · 48 communities (46 shown, 2 thin omitted)
- Extraction: 88% EXTRACTED · 12% INFERRED · 0% AMBIGUOUS · INFERRED: 231 edges (avg confidence: 0.82)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `6c37fb3d`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- View
- CodingKeys
- MeetingAnalysisProvider
- LocalMeetingRepository
- LocalRuntimeStatus
- MeetingReport
- RuntimeSummary
- graphify skill (/graphify)
- MicrophoneCaptureService
- ProcessCancellationToken
- SystemAudioStreamOutput
- AppModel
- .diarizeLocally
- CaptureError
- String
- .analyzeSynchronously
- PermissionsSettingsView
- ReportTemplatesSettingsView
- ContentView
- MeetingReportRecord
- Foundation
- SessionDetailView.swift
- MeetingTranscript
- QuipuUITests
- .run
- CodexCLIMeetingAnalysisService
- PreferencesView.swift
- String
- MeetingApplicationAdapter contract
- Claude CLI report generation
- MeetingModels.swift
- TranscriptContent
- LocalizedError
- AppModel.swift
- ProcessingStage
- SettingsSection
- ReportExportService
- .init
- SettingsGroup
- SessionFilter
- SpeakerDiarizationStatus
- LocalWhisperError
- .stream
- DetailTab
- BobError
- .schemaData
- CodexError
- ReportPromptKit

## God Nodes (most connected - your core abstractions)
1. `AppModel` - 102 edges
2. `MeetingSession` - 81 edges
3. `ReportTemplate` - 42 edges
4. `MeetingTranscript` - 41 edges
5. `LocalMeetingRepository` - 33 edges
6. `MeetingReportRecord` - 32 edges
7. `MeetingReport` - 32 edges
8. `TimeInterval` - 31 edges
9. `QuipuTests` - 24 edges
10. `ReportSectionSpec` - 22 edges

## Surprising Connections (you probably didn't know these)
- `--watch (debounced auto-rebuild)` --semantically_similar_to--> `ActivityBasedSpeakerAttributionService`  [INFERRED] [semantically similar]
  .codex/skills/graphify/references/add-watch.md → README.md
- `Native CLAUDE.md integration (graphify claude install)` --conceptually_related_to--> `Quipu AGENTS.md graphify project rules`  [INFERRED]
  .codex/skills/graphify/references/hooks.md → AGENTS.md
- `.body` --calls--> `KeychainService`  [INFERRED]
  Quipu/Views/PreferencesView.swift → Quipu/Services/KeychainService.swift
- `.body` --calls--> `KeychainService`  [INFERRED]
  Quipu/Views/PreferencesView.swift → Quipu/Services/KeychainService.swift
- `StubCaptureService` --inherits--> `AudioCaptureService`  [EXTRACTED]
  QuipuTests/QuipuTests.swift → Quipu/Services/ServiceProtocols.swift

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Meeting context adapter layering (Accessibility -> Adapter contract -> Teams impl -> Monitor)** — readme_accessibilitysnapshotreader, readme_meetingapplicationadapter, readme_teamsaccessibilityadapter, readme_meetingcontextmonitor [EXTRACTED 1.00]
- **graphify core build pipeline (detect -> extract -> build/cluster)** — codex_skills_graphify_skill_step2_detect_files, codex_skills_graphify_skill_step3_extraction, codex_skills_graphify_skill_step4_build_graph, codex_skills_graphify_skill_step5_label_communities [INFERRED 0.75]

## Communities (48 total, 2 thin omitted)

### Community 0 - "View"
Cohesion: 0.15
Nodes (18): EmptyStateView, .body, RecordingControl, .body, RecordingPrivacyBanner, .body, RenameSessionSheet, .body (+10 more)

### Community 1 - "CodingKeys"
Cohesion: 0.11
Nodes (18): CodingKeys, commitments, date, decisions, duration, engine, executiveSummary, id (+10 more)

### Community 2 - "MeetingAnalysisProvider"
Cohesion: 0.17
Nodes (13): MeetingAnalysisProvider, bob, claude, codex, .id, .name, Self, ReportTemplatePickerSheet (+5 more)

### Community 3 - "LocalMeetingRepository"
Cohesion: 0.09
Nodes (25): JSONDecoder, JSONEncoder, Quipu, LocalMeetingRepository, RepositoryError, encodingFailed, .errorDescription, Bool (+17 more)

### Community 4 - "LocalRuntimeStatus"
Cohesion: 0.09
Nodes (26): Equatable, Int32, KeychainService, String, AIProviderState, checking, loggedOut, missing (+18 more)

### Community 5 - "MeetingReport"
Cohesion: 0.19
Nodes (11): Decoder, Encoder, MeetingReport, .commitments, .decisions, .executiveSummary, .nextSteps, .risks (+3 more)

### Community 6 - "RuntimeSummary"
Cohesion: 0.18
Nodes (13): PermissionRow, .body, .body, RecordingSheetHeader, .body, RuntimeSummary, .analysisDetail, .analysisReady (+5 more)

### Community 7 - "graphify skill (/graphify)"
Cohesion: 0.05
Nodes (48): Quipu AGENTS.md graphify project rules, /graphify add <url>, --watch (debounced auto-rebuild), Token reduction benchmark, FalkorDB export/push, MCP stdio server (--mcp), Neo4j export/push, Wiki export (--wiki) (+40 more)

### Community 8 - "MicrophoneCaptureService"
Cohesion: 0.12
Nodes (12): AnyObject, AVAudioFile, AVAudioPCMBuffer, MicrophoneCaptureService, Bool, Float, URL, Void (+4 more)

### Community 9 - "ProcessCancellationToken"
Cohesion: 0.19
Nodes (8): escaping, ProcessCancellationToken, .wasCancelled, runCancellable(), Bool, processFailed, URL, T

### Community 10 - "SystemAudioStreamOutput"
Cohesion: 0.18
Nodes (10): AVAssetWriter, AVAssetWriterInput, NSObject, Bool, URL, Void, SystemAudioCaptureService, SystemAudioStreamOutput (+2 more)

### Community 11 - "AppModel"
Cohesion: 0.07
Nodes (41): Never, .body, MeetingSession, AudioCaptureStatus, MeetingRepository, Float, UUID, AppModel (+33 more)

### Community 12 - ".diarizeLocally"
Cohesion: 0.09
Nodes (23): AudioPreparationService, PreparationError, .errorDescription, noFrames, renderingFailed, String, URL, DiarizationTurn (+15 more)

### Community 13 - "CaptureError"
Cohesion: 0.29
Nodes (7): CaptureError, displayUnavailable, .errorDescription, microphoneUnavailable, screenRecordingDenied, writerFailed, String

### Community 14 - "String"
Cohesion: 0.22
Nodes (13): Hashable, Identifiable, ReportSectionContent, ReportSectionKind, list, text, ReportSectionSpec, ReportTemplate (+5 more)

### Community 15 - ".analyzeSynchronously"
Cohesion: 0.38
Nodes (3): Any, Process, unavailable

### Community 16 - "PermissionsSettingsView"
Cohesion: 0.20
Nodes (9): App, QuipuApp, .body, PermissionsSettingsView, .body, PreferencesView, .body, Scene (+1 more)

### Community 17 - "ReportTemplatesSettingsView"
Cohesion: 0.15
Nodes (9): ReportTemplateStore, ReportTemplateEditor, ReportTemplatesSettingsView, .body, .selectedTemplate, UUID, Void, TemplateDetailView (+1 more)

### Community 18 - "ContentView"
Cohesion: 0.28
Nodes (7): ContentView, .alertBinding, .filteredSessions, .sessionSelection, Binding, Bool, UUID

### Community 19 - "MeetingReportRecord"
Cohesion: 0.23
Nodes (9): MeetingReportRecord, .reportRecords, ReportContent, .reportGroups, .reportSelection, .selectedGroup, .selectedRecord, .templateSelection (+1 more)

### Community 20 - "Foundation"
Cohesion: 0.20
Nodes (5): AVFoundation, CoreGraphics, Foundation, ScreenCaptureKit, Security

### Community 21 - "SessionDetailView.swift"
Cohesion: 0.24
Nodes (8): AudioContent, .body, AudioFileRow, .body, .validationColor, .validationIcon, ReportSection, .body

### Community 22 - "MeetingTranscript"
Cohesion: 0.21
Nodes (13): MeetingTranscript, .plainText, SpeakerActivityEvent, Double, TimeInterval, .clock, .srtTimestamp, .timestamp (+5 more)

### Community 23 - "QuipuUITests"
Cohesion: 0.25
Nodes (3): QuipuUITests, XCTest, XCTestCase

### Community 24 - ".run"
Cohesion: 0.17
Nodes (9): MeetingProcessingPipeline, MeetingProcessingResult, Int, String, URL, Void, PassthroughDiarizationService, SpeakerDiarizationService (+1 more)

### Community 25 - "CodexCLIMeetingAnalysisService"
Cohesion: 0.43
Nodes (5): BobShellMeetingAnalysisService, ClaudeCLIMeetingAnalysisService, CodexCLIMeetingAnalysisService, Any, MeetingAnalysisService

### Community 26 - "PreferencesView.swift"
Cohesion: 0.17
Nodes (14): BobAPIKeyField, .body, GeneralSettingsView, .body, HFTokenField, .body, PermissionSettingsRow, .body (+6 more)

### Community 27 - "String"
Cohesion: 0.23
Nodes (10): CodingKey, Decodable, CodingKeys, lastMessage, Envelope, LocalWhisperTranscriptionService, String, Timestamps (+2 more)

### Community 28 - "MeetingApplicationAdapter contract"
Cohesion: 0.50
Nodes (4): AccessibilitySnapshotReader, MeetingApplicationAdapter contract, MeetingContextMonitor, TeamsAccessibilityAdapter

### Community 30 - "MeetingModels.swift"
Cohesion: 0.16
Nodes (14): Codable, AudioFileValidation, AudioFileValidationStatus, empty, .isUsable, .label, missing, unreadable (+6 more)

### Community 31 - "TranscriptContent"
Cohesion: 0.31
Nodes (7): StatusBadge, .body, .color, Color, Int, TranscriptContent, .body

### Community 32 - "LocalizedError"
Cohesion: 0.15
Nodes (12): LocalizedError, ProcessTimeoutError, .errorDescription, timedOut, String, ClaudeError, .errorDescription, invalidResponse (+4 more)

### Community 33 - "AppModel.swift"
Cohesion: 0.20
Nodes (8): AppKit, Combine, ObservableObject, os, RecordingElapsedTimer, RecordingElapsedLabel, .body, UniformTypeIdentifiers

### Community 34 - "ProcessingStage"
Cohesion: 0.18
Nodes (11): ProcessingStage, generatingReport, identifyingSpeakers, .label, preparingSources, transcribing, ProcessingStateView, .body (+3 more)

### Community 35 - "SettingsSection"
Cohesion: 0.18
Nodes (11): SettingsSection, general, .id, permissions, .systemImage, templates, .tint, .title (+3 more)

### Community 36 - "ReportExportService"
Cohesion: 0.31
Nodes (4): ReportExportService, String, URL, UTType

### Community 37 - ".init"
Cohesion: 0.22
Nodes (8): Status, completed, failed, .label, processing, readyToProcess, recording, Int

### Community 38 - "SettingsGroup"
Cohesion: 0.39
Nodes (7): Content, SettingsGroup, .body, SettingsIconBadge, .body, Color, Trailing

### Community 39 - "SessionFilter"
Cohesion: 0.25
Nodes (8): SessionFilter, active, all, completed, failed, .id, .title, Self

### Community 40 - "SpeakerDiarizationStatus"
Cohesion: 0.25
Nodes (8): SpeakerDiarizationStatus, applied, failed, .isSuccessful, .label, noSpeakersDetected, notNeeded, unavailable

### Community 41 - "LocalWhisperError"
Cohesion: 0.25
Nodes (8): LocalWhisperError, conversionFailed, .errorDescription, incompleteModel, invalidOutput, missingExecutable, missingModel, noAudio

### Community 42 - ".stream"
Cohesion: 0.33
Nodes (5): CMSampleBuffer, Error, Float, SCStream, SCStreamOutputType

### Community 43 - "DetailTab"
Cohesion: 0.33
Nodes (6): CaseIterable, DetailTab, audio, report, .systemImage, transcript

### Community 44 - "BobError"
Cohesion: 0.33
Nodes (6): BobError, .errorDescription, invalidResponse, missingAPIKey, missingExecutable, unavailable

### Community 45 - ".schemaData"
Cohesion: 0.40
Nodes (3): Data, Bool, Data

### Community 46 - "CodexError"
Cohesion: 0.40
Nodes (5): CodexError, .errorDescription, invalidResponse, missingExecutable, unavailable

## Knowledge Gaps
- **189 isolated node(s):** `.alertBinding`, `.sessionSelection`, `.body`, `all`, `completed` (+184 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 270 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **2 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AppModel` connect `AppModel` to `View`, `MeetingAnalysisProvider`, `LocalMeetingRepository`, `LocalRuntimeStatus`, `RuntimeSummary`, `MicrophoneCaptureService`, `String`, `PermissionsSettingsView`, `ReportTemplatesSettingsView`, `ContentView`, `MeetingReportRecord`, `MeetingTranscript`, `.run`, `CodexCLIMeetingAnalysisService`, `PreferencesView.swift`, `LocalizedError`, `AppModel.swift`, `ProcessingStage`, `ReportExportService`?**
  _High betweenness centrality (0.210) - this node is a cross-community bridge._
- **Why does `MeetingSession` connect `AppModel` to `View`, `LocalMeetingRepository`, `ReportExportService`, `MeetingReport`, `.init`, `SpeakerDiarizationStatus`, `ProcessCancellationToken`, `String`, `.analyzeSynchronously`, `ContentView`, `MeetingReportRecord`, `SessionDetailView.swift`, `MeetingTranscript`, `String`, `MeetingModels.swift`, `TranscriptContent`?**
  _High betweenness centrality (0.169) - this node is a cross-community bridge._
- **Why does `ReportTemplate` connect `String` to `CodingKeys`, `MeetingAnalysisProvider`, `ProcessCancellationToken`, `AppModel`, `.analyzeSynchronously`, `ReportTemplatesSettingsView`, `MeetingTranscript`, `String`, `MeetingModels.swift`?**
  _High betweenness centrality (0.066) - this node is a cross-community bridge._
- **Are the 19 inferred relationships involving `AppModel` (e.g. with `.filteredSessions` and `QuipuApp`) actually correct?**
  _`AppModel` has 19 INFERRED edges - model-reasoned connections that need verification._
- **Are the 6 inferred relationships involving `MeetingSession` (e.g. with `.selectedSession` and `.stopRecording()`) actually correct?**
  _`MeetingSession` has 6 INFERRED edges - model-reasoned connections that need verification._
- **Are the 4 inferred relationships involving `ReportTemplate` (e.g. with `.regenerateReport()` and `.addSection()`) actually correct?**
  _`ReportTemplate` has 4 INFERRED edges - model-reasoned connections that need verification._
- **What connects `.alertBinding`, `.sessionSelection`, `.body` to the rest of the system?**
  _189 weakly-connected nodes found - possible documentation gaps or missing edges._