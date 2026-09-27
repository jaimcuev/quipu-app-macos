# Graph Report - Quipu  (2026-09-27)

## Corpus Check
- 35 files · ~28,687 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 5 file(s) not represented in the graph (top: (none) 1, .pbxproj 1, .xcworkspacedata 1)

## Summary
- 624 nodes · 1407 edges · 30 communities (27 shown, 3 thin omitted)
- Extraction: 92% EXTRACTED · 8% INFERRED · 0% AMBIGUOUS · INFERRED: 117 edges (avg confidence: 0.82)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `cbd87202`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- View
- CodingKeys
- MeetingSession
- LocalMeetingRepository
- LocalRuntimeStatus
- ProcessingStage
- RuntimeSummary
- graphify skill (/graphify)
- SystemAudioStreamOutput
- AppModel
- LocalPyannoteDiarizationService
- .body
- ReportTemplatesSettingsView
- AudioCaptureService
- .save
- Services (protocols, storage, capture, processing)
- SwiftUI
- PreferencesView.swift
- SettingsGroup
- SettingsSection
- .stopRecording
- .startRecording
- .encode
- QuipuUITests
- MeetingAnalysisProvider
- ContentView
- MeetingApplicationAdapter contract
- Claude CLI report generation
- MicrophoneCaptureService
- String

## God Nodes (most connected - your core abstractions)
1. `AppModel` - 76 edges
2. `MeetingSession` - 62 edges
3. `ReportTemplate` - 42 edges
4. `MeetingTranscript` - 35 edges
5. `MeetingReport` - 32 edges
6. `LocalMeetingRepository` - 23 edges
7. `CodingKeys` - 21 edges
8. `TimeInterval` - 21 edges
9. `MeetingAnalysisProvider` - 20 edges
10. `ReportSectionSpec` - 20 edges

## Surprising Connections (you probably didn't know these)
- `--watch (debounced auto-rebuild)` --semantically_similar_to--> `ActivityBasedSpeakerAttributionService`  [INFERRED] [semantically similar]
  .codex/skills/graphify/references/add-watch.md → README.md
- `Native CLAUDE.md integration (graphify claude install)` --conceptually_related_to--> `Quipu AGENTS.md graphify project rules`  [INFERRED]
  .codex/skills/graphify/references/hooks.md → AGENTS.md
- `.selectedSession` --references--> `MeetingSession`  [INFERRED]
  Quipu/ViewModels/AppModel.swift → Quipu/Models/MeetingModels.swift
- `.selectedRecord` --references--> `MeetingSession`  [INFERRED]
  Quipu/Views/SessionDetailView.swift → Quipu/Models/MeetingModels.swift
- `.participantsText` --references--> `MeetingSession`  [INFERRED]
  Quipu/Views/SessionDetailView.swift → Quipu/Models/MeetingModels.swift

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Meeting context adapter layering (Accessibility -> Adapter contract -> Teams impl -> Monitor)** — readme_accessibilitysnapshotreader, readme_meetingapplicationadapter, readme_teamsaccessibilityadapter, readme_meetingcontextmonitor [EXTRACTED 1.00]
- **graphify core build pipeline (detect -> extract -> build/cluster)** — codex_skills_graphify_skill_step2_detect_files, codex_skills_graphify_skill_step3_extraction, codex_skills_graphify_skill_step4_build_graph, codex_skills_graphify_skill_step5_label_communities [INFERRED 0.75]

## Communities (30 total, 3 thin omitted)

### Community 0 - "View"
Cohesion: 0.16
Nodes (15): EmptyStateView, .body, RecordingControl, .body, RecordingPrivacyBanner, .body, SessionRow, .body (+7 more)

### Community 1 - "CodingKeys"
Cohesion: 0.11
Nodes (18): CodingKeys, commitments, date, decisions, duration, engine, executiveSummary, id (+10 more)

### Community 2 - "MeetingSession"
Cohesion: 0.07
Nodes (54): Codable, Decoder, Hashable, Identifiable, MeetingReport, .commitments, .decisions, .executiveSummary (+46 more)

### Community 3 - "LocalMeetingRepository"
Cohesion: 0.11
Nodes (18): JSONDecoder, JSONEncoder, Quipu, LocalMeetingRepository, Bool, Data, FileManager, URL (+10 more)

### Community 4 - "LocalRuntimeStatus"
Cohesion: 0.08
Nodes (26): Equatable, Int32, Int64, KeychainService, String, AIProviderState, checking, loggedOut (+18 more)

### Community 5 - "ProcessingStage"
Cohesion: 0.25
Nodes (8): ProcessingStage, generatingReport, identifyingSpeakers, .label, preparingSources, transcribing, ProcessingStateView, .body

### Community 6 - "RuntimeSummary"
Cohesion: 0.17
Nodes (16): PermissionRow, .body, PermissionsSummary, .body, RecordingSheetHeader, .body, RuntimeSummary, .analysisDetail (+8 more)

### Community 7 - "graphify skill (/graphify)"
Cohesion: 0.07
Nodes (34): Quipu AGENTS.md graphify project rules, /graphify add <url>, --watch (debounced auto-rebuild), Token reduction benchmark, FalkorDB export/push, MCP stdio server (--mcp), Neo4j export/push, Wiki export (--wiki) (+26 more)

### Community 8 - "SystemAudioStreamOutput"
Cohesion: 0.06
Nodes (29): AVAssetWriter, AVAssetWriterInput, AVFoundation, CMSampleBuffer, Combine, CoreGraphics, Error, Foundation (+21 more)

### Community 9 - "AppModel"
Cohesion: 0.14
Nodes (12): ObservableObject, AppModel, .analysisProvider, .isBusy, .isFailure, .isRecording, .microphonePermissionGranted, .screenPermissionGranted (+4 more)

### Community 10 - "LocalPyannoteDiarizationService"
Cohesion: 0.09
Nodes (20): AudioPreparationService, PreparationError, .errorDescription, noFrames, renderingFailed, String, URL, DiarizationTurn (+12 more)

### Community 11 - ".body"
Cohesion: 0.20
Nodes (8): .body, ReportContent, .body, .reportSelection, .selectedRecord, SessionDetailView, .body, .speakerChoices

### Community 12 - "ReportTemplatesSettingsView"
Cohesion: 0.25
Nodes (8): ReportTemplateEditor, ReportTemplatesSettingsView, .body, .selectedTemplate, UUID, Void, TemplateDetailView, .body

### Community 13 - "AudioCaptureService"
Cohesion: 0.13
Nodes (8): AnyObject, MockTranscriptionService, AudioCaptureService, MeetingRepository, SpeakerDiarizationService, URL, UUID, TranscriptionService

### Community 14 - ".save"
Cohesion: 0.25
Nodes (3): String, URL, UTType

### Community 15 - "Services (protocols, storage, capture, processing)"
Cohesion: 0.14
Nodes (14): ActivityBasedSpeakerAttributionService, App Sandbox disabled, Rationale: external binaries need Sandbox off, AudioCaptureService protocol, MeetingAnalysisService protocol, MeetingRepository protocol, Models (session, segments, transcript, report), Quipu (macOS meeting recorder MVP) (+6 more)

### Community 16 - "SwiftUI"
Cohesion: 0.22
Nodes (7): App, AppKit, QuipuApp, .body, PreferencesView, Scene, SwiftUI

### Community 17 - "PreferencesView.swift"
Cohesion: 0.15
Nodes (15): BobAPIKeyField, .body, GeneralSettingsView, .body, HFTokenField, .body, .body, ProviderStatusRow (+7 more)

### Community 18 - "SettingsGroup"
Cohesion: 0.39
Nodes (7): Content, SettingsGroup, .body, SettingsIconBadge, .body, Color, Trailing

### Community 19 - "SettingsSection"
Cohesion: 0.25
Nodes (8): SettingsSection, general, .id, .systemImage, templates, .tint, .title, Self

### Community 20 - ".stopRecording"
Cohesion: 0.40
Nodes (4): AudioCaptureStatus, Float, MenuBarView, .body

### Community 23 - "QuipuUITests"
Cohesion: 0.25
Nodes (3): QuipuUITests, XCTest, XCTestCase

### Community 24 - "MeetingAnalysisProvider"
Cohesion: 0.08
Nodes (31): MeetingAnalysisProvider, bob, claude, codex, .id, .name, Self, AudioContent (+23 more)

### Community 25 - "ContentView"
Cohesion: 0.10
Nodes (22): CaseIterable, ContentView, .alertBinding, .filteredSessions, .sessionSelection, SessionFilter, active, all (+14 more)

### Community 28 - "MeetingApplicationAdapter contract"
Cohesion: 0.50
Nodes (4): AccessibilitySnapshotReader, MeetingApplicationAdapter contract, MeetingContextMonitor, TeamsAccessibilityAdapter

### Community 30 - "MicrophoneCaptureService"
Cohesion: 0.22
Nodes (7): AVAudioFile, AVAudioPCMBuffer, MicrophoneCaptureService, Bool, Float, URL, Void

### Community 32 - "String"
Cohesion: 0.06
Nodes (46): CodingKey, Decodable, LocalizedError, RepositoryError, encodingFailed, .errorDescription, String, BobError (+38 more)

## Knowledge Gaps
- **165 isolated node(s):** `.alertBinding`, `.sessionSelection`, `all`, `completed`, `active` (+160 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 234 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **3 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AppModel` connect `AppModel` to `View`, `String`, `MeetingSession`, `LocalMeetingRepository`, `LocalRuntimeStatus`, `ProcessingStage`, `RuntimeSummary`, `SystemAudioStreamOutput`, `.body`, `ReportTemplatesSettingsView`, `AudioCaptureService`, `.save`, `SwiftUI`, `PreferencesView.swift`, `.stopRecording`, `.startRecording`, `MeetingAnalysisProvider`, `ContentView`?**
  _High betweenness centrality (0.190) - this node is a cross-community bridge._
- **Why does `MeetingSession` connect `MeetingSession` to `View`, `String`, `LocalMeetingRepository`, `AppModel`, `.body`, `AudioCaptureService`, `.save`, `.stopRecording`, `MeetingAnalysisProvider`, `ContentView`?**
  _High betweenness centrality (0.155) - this node is a cross-community bridge._
- **Why does `ReportTemplate` connect `MeetingSession` to `String`, `CodingKeys`, `AppModel`, `ReportTemplatesSettingsView`, `AudioCaptureService`, `.save`, `MeetingAnalysisProvider`?**
  _High betweenness centrality (0.079) - this node is a cross-community bridge._
- **Are the 10 inferred relationships involving `AppModel` (e.g. with `.filteredSessions` and `QuipuApp`) actually correct?**
  _`AppModel` has 10 INFERRED edges - model-reasoned connections that need verification._
- **Are the 5 inferred relationships involving `MeetingSession` (e.g. with `.selectedSession` and `.stopRecording()`) actually correct?**
  _`MeetingSession` has 5 INFERRED edges - model-reasoned connections that need verification._
- **Are the 5 inferred relationships involving `ReportTemplate` (e.g. with `.persistReportTemplates()` and `.regenerateReport()`) actually correct?**
  _`ReportTemplate` has 5 INFERRED edges - model-reasoned connections that need verification._
- **What connects `.alertBinding`, `.sessionSelection`, `all` to the rest of the system?**
  _165 weakly-connected nodes found - possible documentation gaps or missing edges._