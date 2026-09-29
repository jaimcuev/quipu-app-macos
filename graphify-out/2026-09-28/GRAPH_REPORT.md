# Graph Report - Quipu  (2026-09-28)

## Corpus Check
- 40 files · ~35,184 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 5 file(s) not represented in the graph (top: (none) 1, .pbxproj 1, .xcworkspacedata 1)

## Summary
- 783 nodes · 1950 edges · 29 communities (28 shown, 1 thin omitted)
- Extraction: 87% EXTRACTED · 13% INFERRED · 0% AMBIGUOUS · INFERRED: 251 edges (avg confidence: 0.82)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `7ad72c66`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- View
- CodingKeys
- RuntimeSummary
- LocalMeetingRepository
- LocalRuntimeStatus
- Foundation
- String
- graphify skill (/graphify)
- MeetingTranscript
- .transcribeSource
- MeetingAnalysisService
- AppModel
- SwiftUI
- ClaudeError
- .analyzeSynchronously
- ContentView
- ReportTemplate
- MeetingReportRecord
- SystemAudioStreamOutput
- String
- QuipuUITests
- PreferencesView.swift
- MeetingApplicationAdapter contract
- Claude CLI report generation
- LocalizedError
- SettingsSection
- ReportExportService
- SettingsGroup
- SessionFilter

## God Nodes (most connected - your core abstractions)
1. `AppModel` - 114 edges
2. `MeetingSession` - 92 edges
3. `MeetingTranscript` - 43 edges
4. `ReportTemplate` - 42 edges
5. `LocalMeetingRepository` - 34 edges
6. `MeetingReportRecord` - 32 edges
7. `MeetingReport` - 32 edges
8. `TimeInterval` - 31 edges
9. `TranscriptSegment` - 28 edges
10. `.body` - 28 edges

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

## Communities (29 total, 1 thin omitted)

### Community 0 - "View"
Cohesion: 0.15
Nodes (18): EmptyStateView, .body, RecordingControl, .body, RecordingPrivacyBanner, .body, RenameSessionSheet, .body (+10 more)

### Community 1 - "CodingKeys"
Cohesion: 0.11
Nodes (18): CodingKeys, commitments, date, decisions, duration, engine, executiveSummary, id (+10 more)

### Community 2 - "RuntimeSummary"
Cohesion: 0.18
Nodes (13): PermissionRow, .body, .body, RecordingSheetHeader, .body, RuntimeSummary, .analysisDetail, .analysisReady (+5 more)

### Community 3 - "LocalMeetingRepository"
Cohesion: 0.11
Nodes (17): JSONDecoder, JSONEncoder, Quipu, LocalMeetingRepository, Bool, Data, FileManager, URL (+9 more)

### Community 4 - "LocalRuntimeStatus"
Cohesion: 0.08
Nodes (26): Equatable, Int32, KeychainService, String, AIProviderState, checking, loggedOut, missing (+18 more)

### Community 5 - "Foundation"
Cohesion: 0.05
Nodes (31): AppKit, AVAudioFile, AVAudioPCMBuffer, AVFoundation, Combine, CoreGraphics, Foundation, ObservableObject (+23 more)

### Community 6 - "String"
Cohesion: 0.18
Nodes (15): CodingKey, Decodable, CodexCLIMeetingAnalysisService, CodexError, .errorDescription, invalidResponse, missingExecutable, unavailable (+7 more)

### Community 7 - "graphify skill (/graphify)"
Cohesion: 0.05
Nodes (48): Quipu AGENTS.md graphify project rules, /graphify add <url>, --watch (debounced auto-rebuild), Token reduction benchmark, FalkorDB export/push, MCP stdio server (--mcp), Neo4j export/push, Wiki export (--wiki) (+40 more)

### Community 8 - "MeetingTranscript"
Cohesion: 0.06
Nodes (35): AnyObject, MeetingTranscript, .plainText, DiarizationTurn, LocalPyannoteDiarizationService, .scriptURL, Double, Int (+27 more)

### Community 9 - ".transcribeSource"
Cohesion: 0.21
Nodes (11): LocalWhisperError, conversionFailed, .errorDescription, incompleteModel, invalidOutput, missingExecutable, missingModel, noAudio (+3 more)

### Community 10 - "MeetingAnalysisService"
Cohesion: 0.15
Nodes (9): BobError, .errorDescription, invalidResponse, missingAPIKey, missingExecutable, unavailable, BobShellMeetingAnalysisService, Any (+1 more)

### Community 11 - "AppModel"
Cohesion: 0.06
Nodes (41): Never, .body, Int, MeetingSession, AudioCaptureStatus, MeetingRepository, Float, UUID (+33 more)

### Community 12 - "SwiftUI"
Cohesion: 0.40
Nodes (4): App, QuipuApp, Scene, SwiftUI

### Community 13 - "ClaudeError"
Cohesion: 0.40
Nodes (5): ClaudeError, .errorDescription, invalidResponse, missingExecutable, unavailable

### Community 15 - ".analyzeSynchronously"
Cohesion: 0.15
Nodes (13): escaping, Any, Process, ProcessCancellationToken, .wasCancelled, ProcessTimeoutError, .errorDescription, timedOut (+5 more)

### Community 16 - "ContentView"
Cohesion: 0.24
Nodes (8): ContentView, .alertBinding, .deletionConfirmationBinding, .filteredSessions, .sessionSelection, Binding, Bool, UUID

### Community 17 - "ReportTemplate"
Cohesion: 0.19
Nodes (11): ReportTemplate, ReportTemplateStore, ReportTemplateEditor, .body, ReportTemplatesSettingsView, .body, .selectedTemplate, UUID (+3 more)

### Community 19 - "MeetingReportRecord"
Cohesion: 0.06
Nodes (46): Identifiable, MeetingAnalysisProvider, bob, claude, codex, .id, .name, MeetingReportRecord (+38 more)

### Community 20 - "SystemAudioStreamOutput"
Cohesion: 0.14
Nodes (15): AVAssetWriter, AVAssetWriterInput, CMSampleBuffer, NSObject, Bool, Error, Float, URL (+7 more)

### Community 21 - "String"
Cohesion: 0.05
Nodes (63): Codable, Decoder, Encoder, Hashable, AudioFileValidation, AudioFileValidationStatus, empty, .isUsable (+55 more)

### Community 23 - "QuipuUITests"
Cohesion: 0.25
Nodes (3): QuipuUITests, XCTest, XCTestCase

### Community 26 - "PreferencesView.swift"
Cohesion: 0.12
Nodes (21): .body, BobAPIKeyField, .body, GeneralSettingsView, .body, HFTokenField, .body, PermissionSettingsRow (+13 more)

### Community 28 - "MeetingApplicationAdapter contract"
Cohesion: 0.50
Nodes (4): AccessibilitySnapshotReader, MeetingApplicationAdapter contract, MeetingContextMonitor, TeamsAccessibilityAdapter

### Community 32 - "LocalizedError"
Cohesion: 0.08
Nodes (22): LocalizedError, AudioPreparationService, PreparationError, .errorDescription, noFrames, renderingFailed, String, URL (+14 more)

### Community 35 - "SettingsSection"
Cohesion: 0.22
Nodes (9): SettingsSection, general, .id, permissions, .systemImage, templates, .tint, .title (+1 more)

### Community 36 - "ReportExportService"
Cohesion: 0.23
Nodes (4): ReportExportService, String, URL, UTType

### Community 38 - "SettingsGroup"
Cohesion: 0.39
Nodes (7): Content, SettingsGroup, .body, SettingsIconBadge, .body, Color, Trailing

### Community 39 - "SessionFilter"
Cohesion: 0.13
Nodes (15): CaseIterable, SessionFilter, active, all, .compactTitle, completed, failed, .id (+7 more)

## Knowledge Gaps
- **192 isolated node(s):** `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection`, `.body`, `all` (+187 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 271 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **1 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AppModel` connect `AppModel` to `View`, `LocalizedError`, `RuntimeSummary`, `LocalMeetingRepository`, `ReportExportService`, `Foundation`, `LocalRuntimeStatus`, `MeetingTranscript`, `MeetingAnalysisService`, `SwiftUI`, `ContentView`, `ReportTemplate`, `MeetingReportRecord`, `String`, `PreferencesView.swift`?**
  _High betweenness centrality (0.214) - this node is a cross-community bridge._
- **Why does `MeetingSession` connect `AppModel` to `View`, `LocalMeetingRepository`, `ReportExportService`, `String`, `MeetingTranscript`, `MeetingAnalysisService`, `.analyzeSynchronously`, `ContentView`, `MeetingReportRecord`, `String`?**
  _High betweenness centrality (0.178) - this node is a cross-community bridge._
- **Why does `ReportTemplate` connect `ReportTemplate` to `CodingKeys`, `String`, `MeetingAnalysisService`, `AppModel`, `.analyzeSynchronously`, `MeetingReportRecord`, `String`?**
  _High betweenness centrality (0.061) - this node is a cross-community bridge._
- **Are the 20 inferred relationships involving `AppModel` (e.g. with `.filteredSessions` and `QuipuApp`) actually correct?**
  _`AppModel` has 20 INFERRED edges - model-reasoned connections that need verification._
- **Are the 6 inferred relationships involving `MeetingSession` (e.g. with `.selectedSession` and `.stopRecording()`) actually correct?**
  _`MeetingSession` has 6 INFERRED edges - model-reasoned connections that need verification._
- **What connects `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection` to the rest of the system?**
  _192 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `View` be split into smaller, more focused modules?**
  _Cohesion score 0.1471861471861472 - nodes in this community are weakly interconnected._