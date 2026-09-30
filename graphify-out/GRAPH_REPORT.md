# Graph Report - Quipu  (2026-09-29)

## Corpus Check
- 41 files · ~39,902 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 5 file(s) not represented in the graph (top: (none) 1, .pbxproj 1, .xcworkspacedata 1)

## Summary
- 884 nodes · 2253 edges · 38 communities (36 shown, 2 thin omitted)
- Extraction: 87% EXTRACTED · 13% INFERRED · 0% AMBIGUOUS · INFERRED: 296 edges (avg confidence: 0.82)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `1d00ce95`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- String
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
- Sendable
- Foundation
- View
- .analyzeSynchronously
- Codable
- MeetingReportRecord
- MeetingTranscript
- String
- SessionRow
- ReportExportService
- CodexCLIMeetingAnalysisService
- QuipuUITests
- .body
- SpeakerDiarizationStatus
- ReportTemplate
- SourceState
- MeetingApplicationAdapter contract
- Claude CLI report generation
- RuntimeSummary
- PreparationError
- LocalizedError
- ClaudeError
- SwiftUI
- NewProjectSheet
- ContentView
- .diarizeLocally

## God Nodes (most connected - your core abstractions)
1. `AppModel` - 138 edges
2. `MeetingSession` - 103 edges
3. `MeetingTranscript` - 44 edges
4. `ReportTemplate` - 42 edges
5. `MeetingProject` - 36 edges
6. `LocalMeetingRepository` - 35 edges
7. `MeetingReport` - 34 edges
8. `MeetingReportRecord` - 32 edges
9. `TimeInterval` - 31 edges
10. `.body` - 31 edges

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

## Communities (38 total, 2 thin omitted)

### Community 0 - "String"
Cohesion: 0.18
Nodes (12): ObservableObject, EditProjectSheet, .body, RecordingActivityBanner, .body, RecordingControl, .body, RenameSessionSheet (+4 more)

### Community 1 - "MeetingProject"
Cohesion: 0.09
Nodes (25): CodingKey, .selectedHistoryDocument, Array, CodingKeys, clientName, contextSections, id, isDefault (+17 more)

### Community 2 - "CodingKeys"
Cohesion: 0.11
Nodes (18): CodingKeys, commitments, date, decisions, duration, engine, executiveSummary, id (+10 more)

### Community 3 - "LocalMeetingRepository"
Cohesion: 0.11
Nodes (18): JSONDecoder, JSONEncoder, Quipu, LocalMeetingRepository, Bool, Data, FileManager, URL (+10 more)

### Community 4 - "LocalRuntimeStatus"
Cohesion: 0.08
Nodes (26): Equatable, Int32, KeychainService, String, AIProviderState, checking, loggedOut, missing (+18 more)

### Community 5 - "MicrophoneCaptureService"
Cohesion: 0.15
Nodes (10): AnyObject, AVAudioFile, AVAudioPCMBuffer, MicrophoneCaptureService, Bool, Float, URL, Void (+2 more)

### Community 6 - "String"
Cohesion: 0.15
Nodes (16): Decodable, BobError, .errorDescription, invalidResponse, missingAPIKey, missingExecutable, unavailable, BobShellMeetingAnalysisService (+8 more)

### Community 7 - "graphify skill (/graphify)"
Cohesion: 0.05
Nodes (48): Quipu AGENTS.md graphify project rules, /graphify add <url>, --watch (debounced auto-rebuild), Token reduction benchmark, FalkorDB export/push, MCP stdio server (--mcp), Neo4j export/push, Wiki export (--wiki) (+40 more)

### Community 8 - "SessionFilter"
Cohesion: 0.10
Nodes (22): CaseIterable, ProjectWorkspacePage, current, history, .id, .symbol, .title, SessionFilter (+14 more)

### Community 9 - ".transcribeSource"
Cohesion: 0.21
Nodes (11): LocalWhisperError, conversionFailed, .errorDescription, incompleteModel, invalidOutput, missingExecutable, missingModel, noAudio (+3 more)

### Community 10 - "MeetingReport"
Cohesion: 0.22
Nodes (9): Encoder, MeetingReport, .commitments, .decisions, .executiveSummary, .nextSteps, .risks, .tasks (+1 more)

### Community 11 - "AppModel"
Cohesion: 0.06
Nodes (39): App, MeetingSession, QuipuApp, .body, AudioCaptureStatus, MeetingRepository, Float, UUID (+31 more)

### Community 12 - "Sendable"
Cohesion: 0.11
Nodes (18): MeetingProcessingPipeline, MeetingProcessingResult, Int, String, URL, Void, MockTranscriptionService, PassthroughDiarizationService (+10 more)

### Community 13 - "Foundation"
Cohesion: 0.06
Nodes (32): AppKit, AVAssetWriter, AVAssetWriterInput, AVFoundation, CMSampleBuffer, Combine, CoreGraphics, Foundation (+24 more)

### Community 14 - "View"
Cohesion: 0.20
Nodes (15): EmptyStateView, .body, ProjectContextDocumentView, .body, .sourceSessions, ProjectContextProviderSheet, .body, ProjectContextSectionsSheet (+7 more)

### Community 15 - ".analyzeSynchronously"
Cohesion: 0.21
Nodes (9): escaping, Process, ProcessCancellationToken, .wasCancelled, runCancellable(), Bool, ClaudeCLIMeetingAnalysisService, unavailable (+1 more)

### Community 16 - "Codable"
Cohesion: 0.16
Nodes (17): Codable, Hashable, AudioFileValidation, AudioFileValidationStatus, empty, .isUsable, .label, missing (+9 more)

### Community 17 - "MeetingReportRecord"
Cohesion: 0.05
Nodes (49): Identifiable, MeetingAnalysisProvider, bob, claude, codex, .id, .name, MeetingReportRecord (+41 more)

### Community 18 - "MeetingTranscript"
Cohesion: 0.15
Nodes (17): MeetingTranscript, .plainText, TimeInterval, .clock, .srtTimestamp, .timestamp, TranscriptSegment, ActivityBasedSpeakerAttributionService (+9 more)

### Community 19 - "String"
Cohesion: 0.19
Nodes (13): .body, ReportSectionContent, ReportSectionKind, list, text, ReportSectionSpec, Any, Bool (+5 more)

### Community 20 - "SessionRow"
Cohesion: 0.40
Nodes (5): SessionRow, .body, .statusColor, .statusIcon, Color

### Community 21 - "ReportExportService"
Cohesion: 0.23
Nodes (4): ReportExportService, String, URL, UTType

### Community 22 - "CodexCLIMeetingAnalysisService"
Cohesion: 0.17
Nodes (9): CodexCLIMeetingAnalysisService, CodexError, .errorDescription, invalidResponse, missingExecutable, unavailable, Data, Bool (+1 more)

### Community 23 - "QuipuUITests"
Cohesion: 0.25
Nodes (3): QuipuUITests, XCTest, XCTestCase

### Community 24 - ".body"
Cohesion: 0.31
Nodes (7): .body, ProjectSidebar, .body, ProjectSidebarSelection, allMeetings, project, Int

### Community 25 - "SpeakerDiarizationStatus"
Cohesion: 0.12
Nodes (16): SpeakerDiarizationStatus, applied, failed, .isSuccessful, .label, noSpeakersDetected, notNeeded, unavailable (+8 more)

### Community 26 - "ReportTemplate"
Cohesion: 0.05
Nodes (50): Content, ReportTemplate, ReportTemplateStore, BobAPIKeyField, .body, GeneralSettingsView, .body, .needsLocalSetup (+42 more)

### Community 27 - "SourceState"
Cohesion: 0.29
Nodes (7): SourceState, failed, inactive, .label, recording, requestingPermission, unavailable

### Community 28 - "MeetingApplicationAdapter contract"
Cohesion: 0.50
Nodes (4): AccessibilitySnapshotReader, MeetingApplicationAdapter contract, MeetingContextMonitor, TeamsAccessibilityAdapter

### Community 30 - "RuntimeSummary"
Cohesion: 0.13
Nodes (22): PermissionRow, .body, PermissionsSummary, .body, RecordingReadinessBanner, .body, RecordingSheetHeader, .body (+14 more)

### Community 31 - "PreparationError"
Cohesion: 0.40
Nodes (5): PreparationError, .errorDescription, noFrames, renderingFailed, String

### Community 32 - "LocalizedError"
Cohesion: 0.11
Nodes (19): LocalizedError, RepositoryError, encodingFailed, .errorDescription, String, CaptureError, displayUnavailable, .errorDescription (+11 more)

### Community 33 - "ClaudeError"
Cohesion: 0.50
Nodes (4): ClaudeError, .errorDescription, invalidResponse, missingExecutable

### Community 34 - "SwiftUI"
Cohesion: 0.50
Nodes (3): RecordingElapsedLabel, .body, SwiftUI

### Community 41 - "ContentView"
Cohesion: 0.18
Nodes (11): ContentView, .alertBinding, .deletionConfirmationBinding, .filteredSessions, .projectSelection, .projectSessions, .sessionListEmptyState, .sessionSelection (+3 more)

### Community 43 - ".diarizeLocally"
Cohesion: 0.21
Nodes (9): AudioPreparationService, URL, DiarizationTurn, LocalPyannoteDiarizationService, .scriptURL, Double, Int, String (+1 more)

## Knowledge Gaps
- **222 isolated node(s):** `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection`, `allMeetings`, `current` (+217 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 303 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **2 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AppModel` connect `AppModel` to `String`, `MeetingProject`, `LocalizedError`, `LocalMeetingRepository`, `LocalRuntimeStatus`, `MicrophoneCaptureService`, `SessionFilter`, `ContentView`, `Sendable`, `Foundation`, `View`, `MeetingReportRecord`, `MeetingTranscript`, `String`, `ReportExportService`, `.body`, `ReportTemplate`, `RuntimeSummary`?**
  _High betweenness centrality (0.237) - this node is a cross-community bridge._
- **Why does `MeetingSession` connect `AppModel` to `String`, `LocalMeetingRepository`, `String`, `SessionFilter`, `ContentView`, `MeetingReport`, `Sendable`, `View`, `.analyzeSynchronously`, `Codable`, `MeetingReportRecord`, `MeetingTranscript`, `String`, `SessionRow`, `ReportExportService`, `CodexCLIMeetingAnalysisService`, `.body`, `SpeakerDiarizationStatus`?**
  _High betweenness centrality (0.164) - this node is a cross-community bridge._
- **Why does `View` connect `View` to `String`, `SwiftUI`, `NewProjectSheet`, `SessionFilter`, `ContentView`, `AppModel`, `MeetingReportRecord`, `MeetingTranscript`, `SessionRow`, `.body`, `ReportTemplate`, `RuntimeSummary`?**
  _High betweenness centrality (0.063) - this node is a cross-community bridge._
- **Are the 24 inferred relationships involving `AppModel` (e.g. with `.projectSelection` and `.projectSessions`) actually correct?**
  _`AppModel` has 24 INFERRED edges - model-reasoned connections that need verification._
- **Are the 10 inferred relationships involving `MeetingSession` (e.g. with `.filteredSessions` and `.body`) actually correct?**
  _`MeetingSession` has 10 INFERRED edges - model-reasoned connections that need verification._
- **What connects `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection` to the rest of the system?**
  _222 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `MeetingProject` be split into smaller, more focused modules?**
  _Cohesion score 0.09047619047619047 - nodes in this community are weakly interconnected._