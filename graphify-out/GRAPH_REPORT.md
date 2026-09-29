# Graph Report - Quipu  (2026-09-29)

## Corpus Check
- 40 files · ~35,420 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 5 file(s) not represented in the graph (top: (none) 1, .pbxproj 1, .xcworkspacedata 1)

## Summary
- 787 nodes · 1960 edges · 28 communities (27 shown, 1 thin omitted)
- Extraction: 87% EXTRACTED · 13% INFERRED · 0% AMBIGUOUS · INFERRED: 253 edges (avg confidence: 0.82)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `c795fb79`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- View
- CodingKeys
- RuntimeSummary
- MeetingSession
- LocalRuntimeStatus
- Foundation
- String
- graphify skill (/graphify)
- .run
- .transcribeSource
- MeetingTranscript
- AppModel
- .diarizeLocally
- MicrophoneCaptureService
- StartRecordingSheet.swift
- .analyzeSynchronously
- ContentView
- .body
- SessionDetailView
- ReportContent
- SystemAudioStreamOutput
- String
- QuipuUITests
- PreferencesView.swift
- MeetingApplicationAdapter contract
- Claude CLI report generation
- LocalizedError
- SessionFilter

## God Nodes (most connected - your core abstractions)
1. `AppModel` - 115 edges
2. `MeetingSession` - 93 edges
3. `MeetingTranscript` - 43 edges
4. `ReportTemplate` - 42 edges
5. `LocalMeetingRepository` - 34 edges
6. `MeetingReportRecord` - 32 edges
7. `MeetingReport` - 32 edges
8. `TimeInterval` - 31 edges
9. `.body` - 29 edges
10. `TranscriptSegment` - 28 edges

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

## Communities (28 total, 1 thin omitted)

### Community 0 - "View"
Cohesion: 0.17
Nodes (15): EmptyStateView, .body, RecordingControl, .body, RecordingPrivacyBanner, .body, RenameSessionSheet, .body (+7 more)

### Community 1 - "CodingKeys"
Cohesion: 0.11
Nodes (18): CodingKeys, commitments, date, decisions, duration, engine, executiveSummary, id (+10 more)

### Community 2 - "RuntimeSummary"
Cohesion: 0.36
Nodes (7): RuntimeSummary, .analysisDetail, .analysisReady, .body, .whisperDetail, Bool, String

### Community 3 - "MeetingSession"
Cohesion: 0.06
Nodes (33): JSONDecoder, JSONEncoder, Quipu, MeetingReportRecord, MeetingSession, .reportRecords, Date, Int (+25 more)

### Community 4 - "LocalRuntimeStatus"
Cohesion: 0.08
Nodes (26): Equatable, Int32, KeychainService, String, AIProviderState, checking, loggedOut, missing (+18 more)

### Community 5 - "Foundation"
Cohesion: 0.09
Nodes (14): AppKit, AVFoundation, Combine, CoreGraphics, Foundation, os, ReportPromptKit, Bool (+6 more)

### Community 6 - "String"
Cohesion: 0.13
Nodes (15): CodingKey, BobShellMeetingAnalysisService, ClaudeCLIMeetingAnalysisService, ClaudeError, .errorDescription, invalidResponse, missingExecutable, CodexCLIMeetingAnalysisService (+7 more)

### Community 7 - "graphify skill (/graphify)"
Cohesion: 0.05
Nodes (48): Quipu AGENTS.md graphify project rules, /graphify add <url>, --watch (debounced auto-rebuild), Token reduction benchmark, FalkorDB export/push, MCP stdio server (--mcp), Neo4j export/push, Wiki export (--wiki) (+40 more)

### Community 8 - ".run"
Cohesion: 0.08
Nodes (19): AnyObject, MeetingProcessingPipeline, MeetingProcessingResult, Int, String, URL, Void, AudioCaptureService (+11 more)

### Community 9 - ".transcribeSource"
Cohesion: 0.14
Nodes (16): Decodable, AudioPreparationService, URL, LocalWhisperError, conversionFailed, .errorDescription, incompleteModel, invalidOutput (+8 more)

### Community 10 - "MeetingTranscript"
Cohesion: 0.26
Nodes (6): escaping, MeetingTranscript, .plainText, runCancellable(), URL, T

### Community 11 - "AppModel"
Cohesion: 0.06
Nodes (34): Never, ObservableObject, AudioCaptureStatus, MeetingRepository, Float, UUID, AppModel, .analysisProvider (+26 more)

### Community 12 - ".diarizeLocally"
Cohesion: 0.19
Nodes (11): DiarizationTurn, LocalPyannoteDiarizationService, .scriptURL, Double, Int, String, URL, PassthroughDiarizationService (+3 more)

### Community 13 - "MicrophoneCaptureService"
Cohesion: 0.26
Nodes (7): AVAudioFile, AVAudioPCMBuffer, MicrophoneCaptureService, Bool, Float, URL, Void

### Community 14 - "StartRecordingSheet.swift"
Cohesion: 0.27
Nodes (9): PermissionRow, .body, PermissionsSummary, .body, RecordingSheetHeader, .body, StartRecordingSheet, .body (+1 more)

### Community 15 - ".analyzeSynchronously"
Cohesion: 0.25
Nodes (6): Any, Process, ProcessCancellationToken, .wasCancelled, Bool, unavailable

### Community 16 - "ContentView"
Cohesion: 0.24
Nodes (8): ContentView, .alertBinding, .deletionConfirmationBinding, .filteredSessions, .sessionSelection, Binding, Bool, UUID

### Community 17 - ".body"
Cohesion: 0.22
Nodes (6): .body, SessionRow, .body, .statusColor, .statusIcon, Color

### Community 18 - "SessionDetailView"
Cohesion: 0.25
Nodes (8): CaseIterable, DetailTab, audio, report, .systemImage, transcript, SessionDetailView, .speakerChoices

### Community 19 - "ReportContent"
Cohesion: 0.06
Nodes (46): MeetingAnalysisProvider, bob, claude, codex, .id, .name, Self, ProcessingStage (+38 more)

### Community 20 - "SystemAudioStreamOutput"
Cohesion: 0.14
Nodes (15): AVAssetWriter, AVAssetWriterInput, CMSampleBuffer, NSObject, Bool, Error, Float, URL (+7 more)

### Community 21 - "String"
Cohesion: 0.05
Nodes (70): Codable, Decoder, Encoder, Hashable, Identifiable, AudioFileValidation, AudioFileValidationStatus, empty (+62 more)

### Community 23 - "QuipuUITests"
Cohesion: 0.25
Nodes (3): QuipuUITests, XCTest, XCTestCase

### Community 26 - "PreferencesView.swift"
Cohesion: 0.05
Nodes (45): App, Content, QuipuApp, .body, BobAPIKeyField, .body, GeneralSettingsView, .body (+37 more)

### Community 28 - "MeetingApplicationAdapter contract"
Cohesion: 0.50
Nodes (4): AccessibilitySnapshotReader, MeetingApplicationAdapter contract, MeetingContextMonitor, TeamsAccessibilityAdapter

### Community 32 - "LocalizedError"
Cohesion: 0.06
Nodes (35): LocalizedError, PreparationError, .errorDescription, noFrames, renderingFailed, String, RepositoryError, encodingFailed (+27 more)

### Community 39 - "SessionFilter"
Cohesion: 0.18
Nodes (10): SessionFilter, active, all, .compactTitle, completed, failed, .id, .title (+2 more)

## Knowledge Gaps
- **194 isolated node(s):** `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection`, `.body`, `all` (+189 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 273 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **1 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AppModel` connect `AppModel` to `View`, `LocalizedError`, `RuntimeSummary`, `MeetingSession`, `LocalRuntimeStatus`, `Foundation`, `String`, `.run`, `StartRecordingSheet.swift`, `ContentView`, `.body`, `SessionDetailView`, `ReportContent`, `String`, `PreferencesView.swift`?**
  _High betweenness centrality (0.215) - this node is a cross-community bridge._
- **Why does `MeetingSession` connect `MeetingSession` to `View`, `String`, `SessionFilter`, `.run`, `MeetingTranscript`, `AppModel`, `.analyzeSynchronously`, `ContentView`, `.body`, `SessionDetailView`, `ReportContent`, `String`?**
  _High betweenness centrality (0.180) - this node is a cross-community bridge._
- **Why does `ReportTemplate` connect `String` to `CodingKeys`, `MeetingSession`, `Foundation`, `String`, `MeetingTranscript`, `AppModel`, `.analyzeSynchronously`, `ReportContent`, `PreferencesView.swift`?**
  _High betweenness centrality (0.061) - this node is a cross-community bridge._
- **Are the 20 inferred relationships involving `AppModel` (e.g. with `.filteredSessions` and `QuipuApp`) actually correct?**
  _`AppModel` has 20 INFERRED edges - model-reasoned connections that need verification._
- **Are the 6 inferred relationships involving `MeetingSession` (e.g. with `.selectedSession` and `.stopRecording()`) actually correct?**
  _`MeetingSession` has 6 INFERRED edges - model-reasoned connections that need verification._
- **What connects `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection` to the rest of the system?**
  _194 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `CodingKeys` be split into smaller, more focused modules?**
  _Cohesion score 0.1111111111111111 - nodes in this community are weakly interconnected._