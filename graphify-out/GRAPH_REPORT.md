# Graph Report - Quipu  (2026-09-28)

## Corpus Check
- 40 files · ~34,826 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 5 file(s) not represented in the graph (top: (none) 1, .pbxproj 1, .xcworkspacedata 1)

## Summary
- 774 nodes · 1923 edges · 42 communities (39 shown, 3 thin omitted)
- Extraction: 87% EXTRACTED · 13% INFERRED · 0% AMBIGUOUS · INFERRED: 247 edges (avg confidence: 0.82)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `f628085a`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- View
- CodingKeys
- ReportTemplatePickerSheet
- LocalMeetingRepository
- LocalRuntimeStatus
- MeetingReport
- RuntimeSummary
- graphify skill (/graphify)
- MicrophoneCaptureService
- ProcessCancellationToken
- SystemAudioStreamOutput
- AppModel
- LocalPyannoteDiarizationService
- ServiceProtocols.swift
- String
- .analyzeSynchronously
- RecordingElapsedTimer
- ReportTemplate
- ContentView
- ReportContent
- Foundation
- SessionDetailView.swift
- MeetingTranscript
- QuipuUITests
- .run
- MeetingReportRecord
- PreferencesView.swift
- String
- MeetingApplicationAdapter contract
- Claude CLI report generation
- TranscriptContent
- LocalizedError
- ProcessingStage
- SettingsSection
- ReportExportService
- .init
- SettingsGroup
- SessionFilter
- SpeakerDiarizationStatus
- LocalWhisperError
- MeetingAnalysisProvider
- CodexCLIMeetingAnalysisService

## God Nodes (most connected - your core abstractions)
1. `AppModel` - 112 edges
2. `MeetingSession` - 89 edges
3. `ReportTemplate` - 42 edges
4. `MeetingTranscript` - 42 edges
5. `LocalMeetingRepository` - 34 edges
6. `MeetingReportRecord` - 32 edges
7. `MeetingReport` - 32 edges
8. `TimeInterval` - 31 edges
9. `TranscriptSegment` - 26 edges
10. `.body` - 26 edges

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

## Communities (42 total, 3 thin omitted)

### Community 0 - "View"
Cohesion: 0.15
Nodes (18): EmptyStateView, .body, RecordingControl, .body, RecordingPrivacyBanner, .body, RenameSessionSheet, .body (+10 more)

### Community 1 - "CodingKeys"
Cohesion: 0.11
Nodes (18): CodingKeys, commitments, date, decisions, duration, engine, executiveSummary, id (+10 more)

### Community 2 - "ReportTemplatePickerSheet"
Cohesion: 0.36
Nodes (6): ReportTemplatePickerSheet, .body, Binding, Bool, Set, UUID

### Community 3 - "LocalMeetingRepository"
Cohesion: 0.11
Nodes (19): JSONDecoder, JSONEncoder, Quipu, LocalMeetingRepository, Bool, Data, FileManager, URL (+11 more)

### Community 4 - "LocalRuntimeStatus"
Cohesion: 0.08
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
Cohesion: 0.15
Nodes (10): AnyObject, AVAudioFile, AVAudioPCMBuffer, MicrophoneCaptureService, Bool, Float, URL, Void (+2 more)

### Community 9 - "ProcessCancellationToken"
Cohesion: 0.24
Nodes (8): escaping, ProcessCancellationToken, .wasCancelled, runCancellable(), Bool, processFailed, URL, T

### Community 10 - "SystemAudioStreamOutput"
Cohesion: 0.14
Nodes (15): AVAssetWriter, AVAssetWriterInput, CMSampleBuffer, NSObject, Bool, Error, Float, URL (+7 more)

### Community 11 - "AppModel"
Cohesion: 0.06
Nodes (43): Never, .body, MeetingSession, MeetingAnalysisService, MeetingRepository, UUID, AppModel, .analysisProvider (+35 more)

### Community 12 - "LocalPyannoteDiarizationService"
Cohesion: 0.15
Nodes (9): AudioPreparationService, URL, DiarizationTurn, LocalPyannoteDiarizationService, .scriptURL, Double, String, URL (+1 more)

### Community 13 - "ServiceProtocols.swift"
Cohesion: 0.17
Nodes (10): AudioCaptureStatus, CalendarMeetingProvider, SourceState, failed, inactive, recording, requestingPermission, unavailable (+2 more)

### Community 14 - "String"
Cohesion: 0.14
Nodes (24): Codable, Hashable, AudioFileValidation, AudioFileValidationStatus, empty, .isUsable, .label, missing (+16 more)

### Community 15 - ".analyzeSynchronously"
Cohesion: 0.19
Nodes (8): Any, Process, ClaudeCLIMeetingAnalysisService, ClaudeError, .errorDescription, invalidResponse, missingExecutable, unavailable

### Community 16 - "RecordingElapsedTimer"
Cohesion: 0.18
Nodes (9): App, ObservableObject, QuipuApp, .body, RecordingElapsedTimer, RecordingElapsedLabel, .body, Scene (+1 more)

### Community 17 - "ReportTemplate"
Cohesion: 0.24
Nodes (10): ReportTemplate, ReportTemplateEditor, .body, ReportTemplatesSettingsView, .body, .selectedTemplate, UUID, Void (+2 more)

### Community 18 - "ContentView"
Cohesion: 0.28
Nodes (7): ContentView, .alertBinding, .filteredSessions, .sessionSelection, Binding, Bool, UUID

### Community 19 - "ReportContent"
Cohesion: 0.39
Nodes (7): ReportContent, .reportGroups, .reportSelection, .selectedGroup, .selectedRecord, .templateSelection, ReportGroup

### Community 20 - "Foundation"
Cohesion: 0.09
Nodes (14): AppKit, AVFoundation, Combine, CoreGraphics, Foundation, os, ReportPromptKit, Bool (+6 more)

### Community 21 - "SessionDetailView.swift"
Cohesion: 0.21
Nodes (9): AudioContent, .body, ProcessingStateView, .body, ReportSection, .body, SpeakerManagerSheet, .body (+1 more)

### Community 22 - "MeetingTranscript"
Cohesion: 0.19
Nodes (13): MeetingTranscript, .plainText, SpeakerActivityEvent, Double, TimeInterval, .clock, .srtTimestamp, .timestamp (+5 more)

### Community 23 - "QuipuUITests"
Cohesion: 0.25
Nodes (3): QuipuUITests, XCTest, XCTestCase

### Community 24 - ".run"
Cohesion: 0.16
Nodes (11): MeetingProcessingPipeline, MeetingProcessingResult, Int, String, URL, Void, PassthroughDiarizationService, SpeakerDiarizationService (+3 more)

### Community 26 - "PreferencesView.swift"
Cohesion: 0.13
Nodes (19): BobAPIKeyField, .body, GeneralSettingsView, .body, HFTokenField, .body, PermissionSettingsRow, .body (+11 more)

### Community 27 - "String"
Cohesion: 0.19
Nodes (12): CodingKey, Decodable, BobShellMeetingAnalysisService, CodingKeys, lastMessage, Envelope, LocalWhisperTranscriptionService, Any (+4 more)

### Community 28 - "MeetingApplicationAdapter contract"
Cohesion: 0.50
Nodes (4): AccessibilitySnapshotReader, MeetingApplicationAdapter contract, MeetingContextMonitor, TeamsAccessibilityAdapter

### Community 31 - "TranscriptContent"
Cohesion: 0.21
Nodes (10): AudioFileRow, .body, .validationColor, .validationIcon, Color, Int, TranscriptContent, .body (+2 more)

### Community 32 - "LocalizedError"
Cohesion: 0.06
Nodes (35): LocalizedError, PreparationError, .errorDescription, noFrames, renderingFailed, String, RepositoryError, encodingFailed (+27 more)

### Community 34 - "ProcessingStage"
Cohesion: 0.33
Nodes (6): ProcessingStage, generatingReport, identifyingSpeakers, .label, preparingSources, transcribing

### Community 35 - "SettingsSection"
Cohesion: 0.22
Nodes (9): SettingsSection, general, .id, permissions, .systemImage, templates, .tint, .title (+1 more)

### Community 36 - "ReportExportService"
Cohesion: 0.36
Nodes (4): ReportExportService, String, URL, UTType

### Community 37 - ".init"
Cohesion: 0.22
Nodes (8): Status, completed, failed, .label, processing, readyToProcess, recording, Int

### Community 38 - "SettingsGroup"
Cohesion: 0.33
Nodes (8): Content, SettingsGroup, .body, SettingsIconBadge, .body, .body, Color, Trailing

### Community 39 - "SessionFilter"
Cohesion: 0.22
Nodes (9): Identifiable, SessionFilter, active, all, completed, failed, .id, .title (+1 more)

### Community 40 - "SpeakerDiarizationStatus"
Cohesion: 0.18
Nodes (11): SpeakerDiarizationStatus, applied, failed, .isSuccessful, .label, noSpeakersDetected, notNeeded, unavailable (+3 more)

### Community 41 - "LocalWhisperError"
Cohesion: 0.25
Nodes (8): LocalWhisperError, conversionFailed, .errorDescription, incompleteModel, invalidOutput, missingExecutable, missingModel, noAudio

### Community 43 - "MeetingAnalysisProvider"
Cohesion: 0.15
Nodes (13): CaseIterable, MeetingAnalysisProvider, bob, claude, codex, .id, .name, Self (+5 more)

## Knowledge Gaps
- **190 isolated node(s):** `.alertBinding`, `.sessionSelection`, `.body`, `all`, `completed` (+185 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 268 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **3 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AppModel` connect `AppModel` to `View`, `ReportTemplatePickerSheet`, `LocalMeetingRepository`, `LocalRuntimeStatus`, `RuntimeSummary`, `MicrophoneCaptureService`, `ServiceProtocols.swift`, `RecordingElapsedTimer`, `ReportTemplate`, `ContentView`, `ReportContent`, `Foundation`, `MeetingTranscript`, `.run`, `PreferencesView.swift`, `LocalizedError`, `ProcessingStage`, `ReportExportService`, `MeetingAnalysisProvider`?**
  _High betweenness centrality (0.214) - this node is a cross-community bridge._
- **Why does `MeetingSession` connect `AppModel` to `View`, `LocalMeetingRepository`, `ReportExportService`, `MeetingReport`, `.init`, `SessionFilter`, `SpeakerDiarizationStatus`, `CodexCLIMeetingAnalysisService`, `String`, `.analyzeSynchronously`, `ContentView`, `ReportContent`, `SessionDetailView.swift`, `MeetingTranscript`, `MeetingReportRecord`, `String`?**
  _High betweenness centrality (0.171) - this node is a cross-community bridge._
- **Why does `ReportTemplate` connect `ReportTemplate` to `CodingKeys`, `ReportTemplatePickerSheet`, `SessionFilter`, `AppModel`, `CodexCLIMeetingAnalysisService`, `String`, `.analyzeSynchronously`, `Foundation`, `SessionDetailView.swift`, `MeetingTranscript`, `String`?**
  _High betweenness centrality (0.063) - this node is a cross-community bridge._
- **Are the 20 inferred relationships involving `AppModel` (e.g. with `.filteredSessions` and `QuipuApp`) actually correct?**
  _`AppModel` has 20 INFERRED edges - model-reasoned connections that need verification._
- **Are the 6 inferred relationships involving `MeetingSession` (e.g. with `.selectedSession` and `.stopRecording()`) actually correct?**
  _`MeetingSession` has 6 INFERRED edges - model-reasoned connections that need verification._
- **Are the 4 inferred relationships involving `ReportTemplate` (e.g. with `.regenerateReport()` and `.addSection()`) actually correct?**
  _`ReportTemplate` has 4 INFERRED edges - model-reasoned connections that need verification._
- **What connects `.alertBinding`, `.sessionSelection`, `.body` to the rest of the system?**
  _190 weakly-connected nodes found - possible documentation gaps or missing edges._