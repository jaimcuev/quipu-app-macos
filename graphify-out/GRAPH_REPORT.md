# Graph Report - Quipu  (2026-09-27)

## Corpus Check
- 40 files · ~31,142 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 5 file(s) not represented in the graph (top: (none) 1, .pbxproj 1, .xcworkspacedata 1)

## Summary
- 693 nodes · 1637 edges · 30 communities (29 shown, 1 thin omitted)
- Extraction: 89% EXTRACTED · 11% INFERRED · 0% AMBIGUOUS · INFERRED: 185 edges (avg confidence: 0.82)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `cbd87202`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- View
- CodingKeys
- String
- LocalMeetingRepository
- LocalRuntimeStatus
- ProcessingStage
- RuntimeSummary
- graphify skill (/graphify)
- SystemAudioStreamOutput
- CaptureError
- .diarizeLocally
- AppModel
- .analyzeSynchronously
- MeetingTranscript
- ReportExportService
- .analyzeSynchronously
- StartRecordingSheet.swift
- PreferencesView.swift
- SourceState
- SessionHeader
- SessionRow
- TranscriptContent
- ClaudeError
- QuipuUITests
- SessionDetailView.swift
- ContentView
- MeetingApplicationAdapter contract
- Claude CLI report generation
- Foundation
- .transcribeSource

## God Nodes (most connected - your core abstractions)
1. `AppModel` - 86 edges
2. `MeetingSession` - 74 edges
3. `ReportTemplate` - 42 edges
4. `MeetingTranscript` - 37 edges
5. `MeetingReport` - 32 edges
6. `TimeInterval` - 29 edges
7. `LocalMeetingRepository` - 28 edges
8. `MeetingReportRecord` - 26 edges
9. `ReportSectionSpec` - 22 edges
10. `CodingKeys` - 21 edges

## Surprising Connections (you probably didn't know these)
- `--watch (debounced auto-rebuild)` --semantically_similar_to--> `ActivityBasedSpeakerAttributionService`  [INFERRED] [semantically similar]
  .codex/skills/graphify/references/add-watch.md → README.md
- `Native CLAUDE.md integration (graphify claude install)` --conceptually_related_to--> `Quipu AGENTS.md graphify project rules`  [INFERRED]
  .codex/skills/graphify/references/hooks.md → AGENTS.md
- `.participantsText` --references--> `MeetingSession`  [INFERRED]
  Quipu/Views/SessionDetailView.swift → Quipu/Models/MeetingModels.swift
- `.body` --calls--> `KeychainService`  [INFERRED]
  Quipu/Views/PreferencesView.swift → Quipu/Services/KeychainService.swift
- `.body` --calls--> `KeychainService`  [INFERRED]
  Quipu/Views/PreferencesView.swift → Quipu/Services/KeychainService.swift

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Meeting context adapter layering (Accessibility -> Adapter contract -> Teams impl -> Monitor)** — readme_accessibilitysnapshotreader, readme_meetingapplicationadapter, readme_teamsaccessibilityadapter, readme_meetingcontextmonitor [EXTRACTED 1.00]
- **graphify core build pipeline (detect -> extract -> build/cluster)** — codex_skills_graphify_skill_step2_detect_files, codex_skills_graphify_skill_step3_extraction, codex_skills_graphify_skill_step4_build_graph, codex_skills_graphify_skill_step5_label_communities [INFERRED 0.75]

## Communities (30 total, 1 thin omitted)

### Community 0 - "View"
Cohesion: 0.24
Nodes (10): EmptyStateView, .body, RecordingControl, .body, RecordingPrivacyBanner, .body, Void, View (+2 more)

### Community 1 - "CodingKeys"
Cohesion: 0.07
Nodes (35): CodingKey, Decodable, CodingKeys, commitments, date, decisions, duration, engine (+27 more)

### Community 2 - "String"
Cohesion: 0.06
Nodes (50): Codable, Decoder, Encoder, Hashable, Identifiable, MeetingReport, .commitments, .decisions (+42 more)

### Community 3 - "LocalMeetingRepository"
Cohesion: 0.10
Nodes (20): JSONDecoder, JSONEncoder, Quipu, LocalMeetingRepository, Bool, Data, FileManager, URL (+12 more)

### Community 4 - "LocalRuntimeStatus"
Cohesion: 0.08
Nodes (26): Equatable, Int32, Int64, KeychainService, String, AIProviderState, checking, loggedOut (+18 more)

### Community 5 - "ProcessingStage"
Cohesion: 0.33
Nodes (6): ProcessingStage, generatingReport, identifyingSpeakers, .label, preparingSources, transcribing

### Community 6 - "RuntimeSummary"
Cohesion: 0.23
Nodes (11): PermissionRow, .body, .body, RuntimeSummary, .analysisDetail, .analysisReady, .body, .whisperDetail (+3 more)

### Community 7 - "graphify skill (/graphify)"
Cohesion: 0.05
Nodes (48): Quipu AGENTS.md graphify project rules, /graphify add <url>, --watch (debounced auto-rebuild), Token reduction benchmark, FalkorDB export/push, MCP stdio server (--mcp), Neo4j export/push, Wiki export (--wiki) (+40 more)

### Community 8 - "SystemAudioStreamOutput"
Cohesion: 0.14
Nodes (15): AVAssetWriter, AVAssetWriterInput, CMSampleBuffer, NSObject, Bool, Error, Float, URL (+7 more)

### Community 9 - "CaptureError"
Cohesion: 0.08
Nodes (24): LocalizedError, AudioPreparationService, PreparationError, .errorDescription, noFrames, renderingFailed, String, URL (+16 more)

### Community 10 - ".diarizeLocally"
Cohesion: 0.33
Nodes (6): DiarizationTurn, LocalPyannoteDiarizationService, .scriptURL, Double, String, URL

### Community 11 - "AppModel"
Cohesion: 0.06
Nodes (49): Never, .body, MeetingAnalysisProvider, bob, claude, codex, .id, .name (+41 more)

### Community 12 - ".analyzeSynchronously"
Cohesion: 0.17
Nodes (12): escaping, Process, ProcessCancellationToken, .wasCancelled, ProcessTimeoutError, .errorDescription, timedOut, runCancellable() (+4 more)

### Community 13 - "MeetingTranscript"
Cohesion: 0.15
Nodes (14): MeetingTranscript, .plainText, TimeInterval, .clock, .srtTimestamp, .timestamp, ActivityBasedSpeakerAttributionService, String (+6 more)

### Community 14 - "ReportExportService"
Cohesion: 0.27
Nodes (4): ReportExportService, String, URL, UTType

### Community 15 - ".analyzeSynchronously"
Cohesion: 0.22
Nodes (5): ClaudeCLIMeetingAnalysisService, CodexCLIMeetingAnalysisService, Data, Bool, Data

### Community 16 - "StartRecordingSheet.swift"
Cohesion: 0.20
Nodes (7): ObservableObject, RecordingElapsedTimer, RecordingElapsedLabel, .body, RecordingSheetHeader, .body, SwiftUI

### Community 17 - "PreferencesView.swift"
Cohesion: 0.09
Nodes (31): Content, BobAPIKeyField, .body, GeneralSettingsView, .body, HFTokenField, .body, PreferencesView (+23 more)

### Community 18 - "SourceState"
Cohesion: 0.29
Nodes (7): SourceState, failed, inactive, .label, recording, requestingPermission, unavailable

### Community 19 - "SessionHeader"
Cohesion: 0.33
Nodes (6): SessionHeader, .body, .participantsText, StatusBadge, .body, .color

### Community 20 - "SessionRow"
Cohesion: 0.40
Nodes (5): SessionRow, .body, .statusColor, .statusIcon, Color

### Community 21 - "TranscriptContent"
Cohesion: 0.70
Nodes (3): Color, TranscriptContent, .body

### Community 22 - "ClaudeError"
Cohesion: 0.50
Nodes (4): ClaudeError, .errorDescription, invalidResponse, missingExecutable

### Community 23 - "QuipuUITests"
Cohesion: 0.25
Nodes (3): QuipuUITests, XCTest, XCTestCase

### Community 24 - "SessionDetailView.swift"
Cohesion: 0.19
Nodes (11): AudioContent, .body, AudioFileRow, .body, ProcessingStateView, .body, ReportSection, .body (+3 more)

### Community 25 - "ContentView"
Cohesion: 0.08
Nodes (26): App, CaseIterable, ContentView, .alertBinding, .filteredSessions, .sessionSelection, SessionFilter, active (+18 more)

### Community 28 - "MeetingApplicationAdapter contract"
Cohesion: 0.50
Nodes (4): AccessibilitySnapshotReader, MeetingApplicationAdapter contract, MeetingContextMonitor, TeamsAccessibilityAdapter

### Community 30 - "Foundation"
Cohesion: 0.05
Nodes (25): AnyObject, AppKit, AVAudioFile, AVAudioPCMBuffer, AVFoundation, Combine, CoreGraphics, Foundation (+17 more)

### Community 32 - ".transcribeSource"
Cohesion: 0.17
Nodes (12): LocalWhisperError, conversionFailed, .errorDescription, incompleteModel, invalidOutput, missingExecutable, missingModel, noAudio (+4 more)

## Knowledge Gaps
- **168 isolated node(s):** `.alertBinding`, `.sessionSelection`, `all`, `completed`, `active` (+163 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 246 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **1 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AppModel` connect `AppModel` to `View`, `String`, `LocalMeetingRepository`, `LocalRuntimeStatus`, `ProcessingStage`, `RuntimeSummary`, `MeetingTranscript`, `ReportExportService`, `StartRecordingSheet.swift`, `PreferencesView.swift`, `ContentView`, `Foundation`?**
  _High betweenness centrality (0.196) - this node is a cross-community bridge._
- **Why does `MeetingSession` connect `AppModel` to `CodingKeys`, `String`, `LocalMeetingRepository`, `.analyzeSynchronously`, `MeetingTranscript`, `ReportExportService`, `.analyzeSynchronously`, `SessionHeader`, `SessionRow`, `SessionDetailView.swift`, `ContentView`, `Foundation`?**
  _High betweenness centrality (0.168) - this node is a cross-community bridge._
- **Why does `ReportTemplate` connect `String` to `CodingKeys`, `AppModel`, `.analyzeSynchronously`, `.analyzeSynchronously`, `SessionDetailView.swift`, `Foundation`?**
  _High betweenness centrality (0.074) - this node is a cross-community bridge._
- **Are the 14 inferred relationships involving `AppModel` (e.g. with `.filteredSessions` and `QuipuApp`) actually correct?**
  _`AppModel` has 14 INFERRED edges - model-reasoned connections that need verification._
- **Are the 6 inferred relationships involving `MeetingSession` (e.g. with `.selectedSession` and `.stopRecording()`) actually correct?**
  _`MeetingSession` has 6 INFERRED edges - model-reasoned connections that need verification._
- **Are the 4 inferred relationships involving `ReportTemplate` (e.g. with `.regenerateReport()` and `.addSection()`) actually correct?**
  _`ReportTemplate` has 4 INFERRED edges - model-reasoned connections that need verification._
- **What connects `.alertBinding`, `.sessionSelection`, `all` to the rest of the system?**
  _168 weakly-connected nodes found - possible documentation gaps or missing edges._