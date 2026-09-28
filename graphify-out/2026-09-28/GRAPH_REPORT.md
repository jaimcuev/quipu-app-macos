# Graph Report - Quipu  (2026-09-28)

## Corpus Check
- 40 files · ~31,725 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 5 file(s) not represented in the graph (top: (none) 1, .pbxproj 1, .xcworkspacedata 1)

## Summary
- 702 nodes · 1682 edges · 36 communities (34 shown, 2 thin omitted)
- Extraction: 88% EXTRACTED · 12% INFERRED · 0% AMBIGUOUS · INFERRED: 202 edges (avg confidence: 0.82)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `7cedb8a3`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- View
- CodingKeys
- String
- LocalMeetingRepository
- LocalRuntimeStatus
- .jsonSchemaData
- StartRecordingSheet.swift
- graphify skill (/graphify)
- Foundation
- .analyzeSynchronously
- AppModel
- CodexCLIMeetingAnalysisService
- LocalizedError
- .transcribeSource
- SystemAudioStreamOutput
- RecordingElapsedTimer
- PreferencesView.swift
- .body
- .diarizeLocally
- SessionFilter
- AudioPreparationService
- QuipuUITests
- MeetingSession
- CodexError
- RuntimeSummary
- MeetingApplicationAdapter contract
- Claude CLI report generation
- MicrophoneCaptureService
- String
- CaptureError
- SourceState
- SessionDetailView
- ProcessingStage
- .stream
- SessionRow
- ReportPromptKit

## God Nodes (most connected - your core abstractions)
1. `AppModel` - 88 edges
2. `MeetingSession` - 73 edges
3. `ReportTemplate` - 42 edges
4. `MeetingTranscript` - 37 edges
5. `MeetingReportRecord` - 32 edges
6. `MeetingReport` - 32 edges
7. `LocalMeetingRepository` - 30 edges
8. `TimeInterval` - 29 edges
9. `ReportSectionSpec` - 22 edges
10. `CodingKeys` - 21 edges

## Surprising Connections (you probably didn't know these)
- `--watch (debounced auto-rebuild)` --semantically_similar_to--> `ActivityBasedSpeakerAttributionService`  [INFERRED] [semantically similar]
  .codex/skills/graphify/references/add-watch.md → README.md
- `Native CLAUDE.md integration (graphify claude install)` --conceptually_related_to--> `Quipu AGENTS.md graphify project rules`  [INFERRED]
  .codex/skills/graphify/references/hooks.md → AGENTS.md
- `.selectedSession` --references--> `MeetingSession`  [INFERRED]
  Quipu/ViewModels/AppModel.swift → Quipu/Models/MeetingModels.swift
- `.body` --calls--> `KeychainService`  [INFERRED]
  Quipu/Views/PreferencesView.swift → Quipu/Services/KeychainService.swift
- `.body` --calls--> `KeychainService`  [INFERRED]
  Quipu/Views/PreferencesView.swift → Quipu/Services/KeychainService.swift

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Meeting context adapter layering (Accessibility -> Adapter contract -> Teams impl -> Monitor)** — readme_accessibilitysnapshotreader, readme_meetingapplicationadapter, readme_teamsaccessibilityadapter, readme_meetingcontextmonitor [EXTRACTED 1.00]
- **graphify core build pipeline (detect -> extract -> build/cluster)** — codex_skills_graphify_skill_step2_detect_files, codex_skills_graphify_skill_step3_extraction, codex_skills_graphify_skill_step4_build_graph, codex_skills_graphify_skill_step5_label_communities [INFERRED 0.75]

## Communities (36 total, 2 thin omitted)

### Community 0 - "View"
Cohesion: 0.29
Nodes (8): RecordingControl, .body, RecordingPrivacyBanner, .body, Void, View, WelcomeView, .body

### Community 1 - "CodingKeys"
Cohesion: 0.11
Nodes (18): CodingKeys, commitments, date, decisions, duration, engine, executiveSummary, id (+10 more)

### Community 2 - "String"
Cohesion: 0.06
Nodes (55): Codable, Decoder, Encoder, Hashable, Identifiable, MeetingReport, .commitments, .decisions (+47 more)

### Community 3 - "LocalMeetingRepository"
Cohesion: 0.11
Nodes (20): JSONDecoder, JSONEncoder, Quipu, LocalMeetingRepository, Bool, Data, FileManager, URL (+12 more)

### Community 4 - "LocalRuntimeStatus"
Cohesion: 0.08
Nodes (26): Equatable, Int32, Int64, KeychainService, String, AIProviderState, checking, loggedOut (+18 more)

### Community 5 - ".jsonSchemaData"
Cohesion: 0.40
Nodes (3): Data, Bool, Data

### Community 6 - "StartRecordingSheet.swift"
Cohesion: 0.27
Nodes (9): PermissionRow, .body, PermissionsSummary, .body, RecordingSheetHeader, .body, StartRecordingSheet, .body (+1 more)

### Community 7 - "graphify skill (/graphify)"
Cohesion: 0.05
Nodes (48): Quipu AGENTS.md graphify project rules, /graphify add <url>, --watch (debounced auto-rebuild), Token reduction benchmark, FalkorDB export/push, MCP stdio server (--mcp), Neo4j export/push, Wiki export (--wiki) (+40 more)

### Community 8 - "Foundation"
Cohesion: 0.17
Nodes (9): AppKit, AVFoundation, Combine, CoreGraphics, Foundation, os, ScreenCaptureKit, Security (+1 more)

### Community 9 - ".analyzeSynchronously"
Cohesion: 0.22
Nodes (9): escaping, Process, ProcessCancellationToken, .wasCancelled, runCancellable(), Bool, ClaudeCLIMeetingAnalysisService, unavailable (+1 more)

### Community 11 - "AppModel"
Cohesion: 0.06
Nodes (31): AnyObject, Never, MeetingAnalysisProvider, bob, claude, codex, .id, .name (+23 more)

### Community 12 - "CodexCLIMeetingAnalysisService"
Cohesion: 0.24
Nodes (5): BobShellMeetingAnalysisService, CodexCLIMeetingAnalysisService, PassthroughDiarizationService, Any, MeetingAnalysisService

### Community 13 - "LocalizedError"
Cohesion: 0.11
Nodes (19): LocalizedError, RepositoryError, encodingFailed, .errorDescription, String, ProcessTimeoutError, .errorDescription, timedOut (+11 more)

### Community 14 - ".transcribeSource"
Cohesion: 0.21
Nodes (11): LocalWhisperError, conversionFailed, .errorDescription, incompleteModel, invalidOutput, missingExecutable, missingModel, noAudio (+3 more)

### Community 15 - "SystemAudioStreamOutput"
Cohesion: 0.18
Nodes (11): AVAssetWriter, AVAssetWriterInput, NSObject, Bool, Float, URL, Void, SystemAudioCaptureService (+3 more)

### Community 16 - "RecordingElapsedTimer"
Cohesion: 0.16
Nodes (11): App, ObservableObject, QuipuApp, .body, RecordingElapsedTimer, MenuBarView, .body, RecordingElapsedLabel (+3 more)

### Community 17 - "PreferencesView.swift"
Cohesion: 0.07
Nodes (39): Content, BobAPIKeyField, .body, GeneralSettingsView, .body, HFTokenField, .body, PreferencesView (+31 more)

### Community 18 - ".body"
Cohesion: 0.22
Nodes (11): ContentView, .alertBinding, .body, .filteredSessions, .sessionSelection, EmptyStateView, .body, Binding (+3 more)

### Community 20 - ".diarizeLocally"
Cohesion: 0.29
Nodes (6): DiarizationTurn, LocalPyannoteDiarizationService, .scriptURL, Double, String, URL

### Community 21 - "SessionFilter"
Cohesion: 0.25
Nodes (8): SessionFilter, active, all, completed, failed, .id, .title, Self

### Community 22 - "AudioPreparationService"
Cohesion: 0.22
Nodes (7): AudioPreparationService, PreparationError, .errorDescription, noFrames, renderingFailed, String, URL

### Community 23 - "QuipuUITests"
Cohesion: 0.25
Nodes (3): QuipuUITests, XCTest, XCTestCase

### Community 24 - "MeetingSession"
Cohesion: 0.06
Nodes (42): MeetingReportRecord, MeetingSession, .reportRecords, ReportExportService, String, URL, AudioContent, .body (+34 more)

### Community 25 - "CodexError"
Cohesion: 0.40
Nodes (5): CodexError, .errorDescription, invalidResponse, missingExecutable, unavailable

### Community 27 - "RuntimeSummary"
Cohesion: 0.36
Nodes (7): RuntimeSummary, .analysisDetail, .analysisReady, .body, .whisperDetail, Bool, String

### Community 28 - "MeetingApplicationAdapter contract"
Cohesion: 0.50
Nodes (4): AccessibilitySnapshotReader, MeetingApplicationAdapter contract, MeetingContextMonitor, TeamsAccessibilityAdapter

### Community 30 - "MicrophoneCaptureService"
Cohesion: 0.26
Nodes (7): AVAudioFile, AVAudioPCMBuffer, MicrophoneCaptureService, Bool, Float, URL, Void

### Community 32 - "String"
Cohesion: 0.36
Nodes (9): CodingKey, Decodable, CodingKeys, lastMessage, Envelope, String, Timestamps, WhisperOutput (+1 more)

### Community 33 - "CaptureError"
Cohesion: 0.29
Nodes (7): CaptureError, displayUnavailable, .errorDescription, microphoneUnavailable, screenRecordingDenied, writerFailed, String

### Community 34 - "SourceState"
Cohesion: 0.15
Nodes (11): AudioCaptureStatus, CalendarMeetingProvider, SourceState, failed, inactive, .label, recording, requestingPermission (+3 more)

### Community 35 - "SessionDetailView"
Cohesion: 0.25
Nodes (8): CaseIterable, DetailTab, audio, report, .systemImage, transcript, SessionDetailView, .speakerChoices

### Community 36 - "ProcessingStage"
Cohesion: 0.33
Nodes (6): ProcessingStage, generatingReport, identifyingSpeakers, .label, preparingSources, transcribing

### Community 37 - ".stream"
Cohesion: 0.40
Nodes (4): CMSampleBuffer, Error, SCStream, SCStreamOutputType

### Community 38 - "SessionRow"
Cohesion: 0.40
Nodes (5): SessionRow, .body, .statusColor, .statusIcon, Color

## Knowledge Gaps
- **169 isolated node(s):** `.alertBinding`, `.sessionSelection`, `all`, `completed`, `active` (+164 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 247 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **2 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AppModel` connect `AppModel` to `View`, `String`, `SourceState`, `LocalMeetingRepository`, `ProcessingStage`, `LocalRuntimeStatus`, `SessionDetailView`, `Foundation`, `StartRecordingSheet.swift`, `CodexCLIMeetingAnalysisService`, `RecordingElapsedTimer`, `PreferencesView.swift`, `.body`, `MeetingSession`, `RuntimeSummary`?**
  _High betweenness centrality (0.196) - this node is a cross-community bridge._
- **Why does `MeetingSession` connect `MeetingSession` to `String`, `LocalMeetingRepository`, `SessionDetailView`, `SessionRow`, `.analyzeSynchronously`, `AppModel`, `CodexCLIMeetingAnalysisService`, `.body`?**
  _High betweenness centrality (0.163) - this node is a cross-community bridge._
- **Why does `ReportTemplate` connect `String` to `CodingKeys`, `.analyzeSynchronously`, `AppModel`, `CodexCLIMeetingAnalysisService`, `PreferencesView.swift`, `MeetingSession`?**
  _High betweenness centrality (0.072) - this node is a cross-community bridge._
- **Are the 16 inferred relationships involving `AppModel` (e.g. with `.filteredSessions` and `QuipuApp`) actually correct?**
  _`AppModel` has 16 INFERRED edges - model-reasoned connections that need verification._
- **Are the 5 inferred relationships involving `MeetingSession` (e.g. with `.selectedSession` and `.stopRecording()`) actually correct?**
  _`MeetingSession` has 5 INFERRED edges - model-reasoned connections that need verification._
- **Are the 4 inferred relationships involving `ReportTemplate` (e.g. with `.regenerateReport()` and `.addSection()`) actually correct?**
  _`ReportTemplate` has 4 INFERRED edges - model-reasoned connections that need verification._
- **What connects `.alertBinding`, `.sessionSelection`, `all` to the rest of the system?**
  _169 weakly-connected nodes found - possible documentation gaps or missing edges._