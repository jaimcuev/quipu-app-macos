# Graph Report - Quipu  (2026-09-27)

## Corpus Check
- 40 files · ~31,521 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 5 file(s) not represented in the graph (top: (none) 1, .pbxproj 1, .xcworkspacedata 1)

## Summary
- 700 nodes · 1672 edges · 30 communities (29 shown, 1 thin omitted)
- Extraction: 88% EXTRACTED · 12% INFERRED · 0% AMBIGUOUS · INFERRED: 198 edges (avg confidence: 0.82)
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
- .analyzeSynchronously
- .jsonSchemaData
- RuntimeSummary
- graphify skill (/graphify)
- Foundation
- BobError
- .transcribeSource
- AppModel
- CodexCLIMeetingAnalysisService
- LocalizedError
- LocalWhisperError
- ReportTemplatesSettingsView
- SwiftUI
- PreferencesView.swift
- ContentView
- TranscriptContent
- SettingsGroup
- SettingsSection
- PreparationError
- QuipuUITests
- MeetingReportRecord
- CodexError
- MeetingApplicationAdapter contract
- Claude CLI report generation
- MicrophoneCaptureService
- String

## God Nodes (most connected - your core abstractions)
1. `AppModel` - 87 edges
2. `MeetingSession` - 73 edges
3. `ReportTemplate` - 42 edges
4. `MeetingTranscript` - 37 edges
5. `MeetingReportRecord` - 32 edges
6. `MeetingReport` - 32 edges
7. `TimeInterval` - 29 edges
8. `LocalMeetingRepository` - 29 edges
9. `ReportSectionSpec` - 22 edges
10. `CodingKeys` - 21 edges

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

## Communities (30 total, 1 thin omitted)

### Community 0 - "View"
Cohesion: 0.17
Nodes (14): ObservableObject, EmptyStateView, .body, RecordingControl, .body, RecordingPrivacyBanner, .body, Void (+6 more)

### Community 1 - "CodingKeys"
Cohesion: 0.11
Nodes (18): CodingKeys, commitments, date, decisions, duration, engine, executiveSummary, id (+10 more)

### Community 2 - "String"
Cohesion: 0.06
Nodes (51): Codable, Decoder, Encoder, Hashable, Identifiable, MeetingReport, .commitments, .decisions (+43 more)

### Community 3 - "LocalMeetingRepository"
Cohesion: 0.11
Nodes (20): JSONDecoder, JSONEncoder, Quipu, LocalMeetingRepository, Bool, Data, FileManager, URL (+12 more)

### Community 4 - ".analyzeSynchronously"
Cohesion: 0.05
Nodes (44): Equatable, escaping, Int32, Int64, KeychainService, String, DiarizationTurn, LocalPyannoteDiarizationService (+36 more)

### Community 5 - ".jsonSchemaData"
Cohesion: 0.22
Nodes (5): Data, ReportPromptKit, Bool, Data, String

### Community 6 - "RuntimeSummary"
Cohesion: 0.17
Nodes (16): PermissionRow, .body, PermissionsSummary, .body, RecordingSheetHeader, .body, RuntimeSummary, .analysisDetail (+8 more)

### Community 7 - "graphify skill (/graphify)"
Cohesion: 0.05
Nodes (48): Quipu AGENTS.md graphify project rules, /graphify add <url>, --watch (debounced auto-rebuild), Token reduction benchmark, FalkorDB export/push, MCP stdio server (--mcp), Neo4j export/push, Wiki export (--wiki) (+40 more)

### Community 8 - "Foundation"
Cohesion: 0.06
Nodes (32): AppKit, AVAssetWriter, AVAssetWriterInput, AVFoundation, CMSampleBuffer, Combine, CoreGraphics, Foundation (+24 more)

### Community 9 - "BobError"
Cohesion: 0.33
Nodes (6): BobError, .errorDescription, invalidResponse, missingAPIKey, missingExecutable, unavailable

### Community 10 - ".transcribeSource"
Cohesion: 0.31
Nodes (5): AudioPreparationService, URL, processFailed, LocalWhisperTranscriptionService, URL

### Community 11 - "AppModel"
Cohesion: 0.07
Nodes (35): Never, .body, MeetingSession, ReportExportService, String, URL, MeetingRepository, URL (+27 more)

### Community 12 - "CodexCLIMeetingAnalysisService"
Cohesion: 0.27
Nodes (7): BobShellMeetingAnalysisService, ClaudeCLIMeetingAnalysisService, CodexCLIMeetingAnalysisService, PassthroughDiarizationService, Any, MeetingAnalysisService, SpeakerDiarizationService

### Community 13 - "LocalizedError"
Cohesion: 0.22
Nodes (9): LocalizedError, RepositoryError, encodingFailed, .errorDescription, String, ClaudeError, .errorDescription, invalidResponse (+1 more)

### Community 14 - "LocalWhisperError"
Cohesion: 0.25
Nodes (8): LocalWhisperError, conversionFailed, .errorDescription, incompleteModel, invalidOutput, missingExecutable, missingModel, noAudio

### Community 15 - "ReportTemplatesSettingsView"
Cohesion: 0.25
Nodes (8): ReportTemplateEditor, ReportTemplatesSettingsView, .body, .selectedTemplate, UUID, Void, TemplateDetailView, .body

### Community 16 - "SwiftUI"
Cohesion: 0.25
Nodes (7): App, QuipuApp, .body, MenuBarView, PreferencesView, Scene, SwiftUI

### Community 17 - "PreferencesView.swift"
Cohesion: 0.15
Nodes (15): BobAPIKeyField, .body, GeneralSettingsView, .body, HFTokenField, .body, .body, ProviderStatusRow (+7 more)

### Community 18 - "ContentView"
Cohesion: 0.10
Nodes (21): ContentView, .alertBinding, .filteredSessions, .sessionSelection, SessionFilter, active, all, completed (+13 more)

### Community 19 - "TranscriptContent"
Cohesion: 0.36
Nodes (6): StatusBadge, .body, .color, Color, TranscriptContent, .body

### Community 20 - "SettingsGroup"
Cohesion: 0.39
Nodes (7): Content, SettingsGroup, .body, SettingsIconBadge, .body, Color, Trailing

### Community 21 - "SettingsSection"
Cohesion: 0.25
Nodes (8): SettingsSection, general, .id, .systemImage, templates, .tint, .title, Self

### Community 22 - "PreparationError"
Cohesion: 0.40
Nodes (5): PreparationError, .errorDescription, noFrames, renderingFailed, String

### Community 23 - "QuipuUITests"
Cohesion: 0.25
Nodes (3): QuipuUITests, XCTest, XCTestCase

### Community 24 - "MeetingReportRecord"
Cohesion: 0.06
Nodes (45): CaseIterable, MeetingAnalysisProvider, bob, claude, codex, .id, .name, MeetingReportRecord (+37 more)

### Community 25 - "CodexError"
Cohesion: 0.40
Nodes (5): CodexError, .errorDescription, invalidResponse, missingExecutable, unavailable

### Community 28 - "MeetingApplicationAdapter contract"
Cohesion: 0.50
Nodes (4): AccessibilitySnapshotReader, MeetingApplicationAdapter contract, MeetingContextMonitor, TeamsAccessibilityAdapter

### Community 30 - "MicrophoneCaptureService"
Cohesion: 0.07
Nodes (22): AnyObject, AVAudioFile, AVAudioPCMBuffer, MicrophoneCaptureService, Bool, Float, URL, Void (+14 more)

### Community 32 - "String"
Cohesion: 0.29
Nodes (9): CodingKey, Decodable, CodingKeys, lastMessage, Envelope, String, Timestamps, WhisperOutput (+1 more)

## Knowledge Gaps
- **168 isolated node(s):** `.alertBinding`, `.sessionSelection`, `all`, `completed`, `active` (+163 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 246 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **1 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AppModel` connect `AppModel` to `View`, `String`, `LocalMeetingRepository`, `.analyzeSynchronously`, `RuntimeSummary`, `Foundation`, `CodexCLIMeetingAnalysisService`, `ReportTemplatesSettingsView`, `SwiftUI`, `PreferencesView.swift`, `ContentView`, `MeetingReportRecord`, `MicrophoneCaptureService`?**
  _High betweenness centrality (0.195) - this node is a cross-community bridge._
- **Why does `MeetingSession` connect `AppModel` to `String`, `String`, `LocalMeetingRepository`, `.analyzeSynchronously`, `ContentView`, `TranscriptContent`, `MeetingReportRecord`?**
  _High betweenness centrality (0.163) - this node is a cross-community bridge._
- **Why does `ReportTemplate` connect `String` to `String`, `CodingKeys`, `.analyzeSynchronously`, `AppModel`, `ReportTemplatesSettingsView`, `MeetingReportRecord`, `MicrophoneCaptureService`?**
  _High betweenness centrality (0.072) - this node is a cross-community bridge._
- **Are the 15 inferred relationships involving `AppModel` (e.g. with `.filteredSessions` and `QuipuApp`) actually correct?**
  _`AppModel` has 15 INFERRED edges - model-reasoned connections that need verification._
- **Are the 5 inferred relationships involving `MeetingSession` (e.g. with `.selectedSession` and `.stopRecording()`) actually correct?**
  _`MeetingSession` has 5 INFERRED edges - model-reasoned connections that need verification._
- **Are the 4 inferred relationships involving `ReportTemplate` (e.g. with `.regenerateReport()` and `.addSection()`) actually correct?**
  _`ReportTemplate` has 4 INFERRED edges - model-reasoned connections that need verification._
- **What connects `.alertBinding`, `.sessionSelection`, `all` to the rest of the system?**
  _168 weakly-connected nodes found - possible documentation gaps or missing edges._