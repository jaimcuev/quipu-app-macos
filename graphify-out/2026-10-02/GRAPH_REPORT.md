# Graph Report - Quipu  (2026-10-02)

## Corpus Check
- 44 files · ~43,566 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 5 file(s) not represented in the graph (top: (none) 1, .pbxproj 1, .xcworkspacedata 1)

## Summary
- 962 nodes · 2483 edges · 38 communities (37 shown, 1 thin omitted)
- Extraction: 86% EXTRACTED · 14% INFERRED · 0% AMBIGUOUS · INFERRED: 340 edges (avg confidence: 0.82)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `5ec16ffe`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- View
- MeetingProject
- CodingKeys
- LocalMeetingRepository
- LocalRuntimeStatus
- MicrophoneCaptureService
- String
- graphify skill (/graphify)
- SessionFilter
- .init
- ProjectContextDocument
- AppModel
- TranscriptSourceMode
- SystemAudioStreamOutput
- Foundation
- .analyzeSynchronously
- AudioFileRow
- CodexCLIMeetingAnalysisService
- TranscriptContent
- SessionDetailView.swift
- SessionRow
- ReportExportService
- QuipuUITests
- SessionHeader
- .stopRecording
- ReportTemplate
- MeetingApplicationAdapter contract
- Claude CLI report generation
- RuntimeSummary
- .count
- AudioPreparationService
- MeetingAnalysisProvider
- String
- LocalizedError
- TranscriptSegmentRow
- .transcribeSource
- ContentView
- MeetingTranscript

## God Nodes (most connected - your core abstractions)
1. `AppModel` - 150 edges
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

## Communities (38 total, 1 thin omitted)

### Community 0 - "View"
Cohesion: 0.14
Nodes (24): .body, EditProjectSheet, .body, EmptyStateView, .body, NewProjectSheet, .body, ProjectContextProviderSheet (+16 more)

### Community 1 - "MeetingProject"
Cohesion: 0.29
Nodes (5): ProjectContextSectionsSheet, MeetingProject, Bool, String, .selectedProject

### Community 2 - "CodingKeys"
Cohesion: 0.07
Nodes (29): CodingKey, CodingKeys, commitments, date, decisions, duration, engine, executiveSummary (+21 more)

### Community 3 - "LocalMeetingRepository"
Cohesion: 0.10
Nodes (20): JSONDecoder, JSONEncoder, LocalMeetingRepository, Bool, Data, FileManager, URL, UUID (+12 more)

### Community 4 - "LocalRuntimeStatus"
Cohesion: 0.08
Nodes (26): Equatable, Int32, KeychainService, String, AIProviderState, checking, loggedOut, missing (+18 more)

### Community 5 - "MicrophoneCaptureService"
Cohesion: 0.08
Nodes (25): AVAudioFormat, AVAudioFramePosition, CMAudioFormatDescription, FragmentedAudioWriter, Any, AVAssetWriter, AVAssetWriterInput, AVAudioPCMBuffer (+17 more)

### Community 6 - "String"
Cohesion: 0.15
Nodes (16): Decodable, BobError, .errorDescription, invalidResponse, missingAPIKey, missingExecutable, unavailable, BobShellMeetingAnalysisService (+8 more)

### Community 7 - "graphify skill (/graphify)"
Cohesion: 0.05
Nodes (48): Quipu AGENTS.md graphify project rules, /graphify add <url>, --watch (debounced auto-rebuild), Token reduction benchmark, FalkorDB export/push, MCP stdio server (--mcp), Neo4j export/push, Wiki export (--wiki) (+40 more)

### Community 8 - "SessionFilter"
Cohesion: 0.11
Nodes (20): CaseIterable, ProjectWorkspacePage, current, history, .id, .symbol, .title, SessionFilter (+12 more)

### Community 9 - ".init"
Cohesion: 0.23
Nodes (6): Array, ProjectContextStore, ProjectStore, FileManager, URL, UUID

### Community 10 - "ProjectContextDocument"
Cohesion: 0.26
Nodes (9): ProjectContextDocumentView, .body, .sourceSessions, ProjectWorkspaceView, .body, .selectedHistoryDocument, ProjectContextDocument, Date (+1 more)

### Community 11 - "AppModel"
Cohesion: 0.05
Nodes (40): MeetingReportRecord, MeetingSession, .reportRecords, MeetingRepository, URL, UUID, AppModel, .analysisProvider (+32 more)

### Community 12 - "TranscriptSourceMode"
Cohesion: 0.20
Nodes (11): TranscriptSourceMode, both, bothDeduplicated, .detail, .id, microphoneOnly, systemOnly, .title (+3 more)

### Community 13 - "SystemAudioStreamOutput"
Cohesion: 0.14
Nodes (16): CMSampleBuffer, NSObject, AVAssetWriter, AVAssetWriterInput, Bool, Error, Float, String (+8 more)

### Community 14 - "Foundation"
Cohesion: 0.06
Nodes (28): Accelerate, AppKit, AVFoundation, Combine, CoreGraphics, Foundation, os, Quipu (+20 more)

### Community 15 - ".analyzeSynchronously"
Cohesion: 0.18
Nodes (10): escaping, Any, Process, ProcessCancellationToken, .wasCancelled, runCancellable(), Bool, ClaudeCLIMeetingAnalysisService (+2 more)

### Community 16 - "AudioFileRow"
Cohesion: 0.32
Nodes (6): AudioContent, .body, AudioFileRow, .body, .validationColor, .validationIcon

### Community 17 - "CodexCLIMeetingAnalysisService"
Cohesion: 0.14
Nodes (10): CodexCLIMeetingAnalysisService, CodexError, .errorDescription, invalidResponse, missingExecutable, unavailable, Data, Bool (+2 more)

### Community 18 - "TranscriptContent"
Cohesion: 0.20
Nodes (10): MergeRecordingPickerSheet, .body, Binding, Bool, Int, Never, Task, UUID (+2 more)

### Community 19 - "SessionDetailView.swift"
Cohesion: 0.36
Nodes (6): ProcessingStateView, .body, SpeakerManagerSheet, Void, TranscriptSegmentEditor, .body

### Community 20 - "SessionRow"
Cohesion: 0.40
Nodes (5): SessionRow, .body, .statusColor, .statusIcon, Color

### Community 21 - "ReportExportService"
Cohesion: 0.30
Nodes (4): ReportExportService, String, URL, UTType

### Community 23 - "QuipuUITests"
Cohesion: 0.25
Nodes (3): QuipuUITests, XCTest, XCTestCase

### Community 24 - "SessionHeader"
Cohesion: 0.29
Nodes (7): SessionHeader, .body, .participantsText, StatusBadge, .body, .color, Color

### Community 25 - ".stopRecording"
Cohesion: 0.06
Nodes (34): AnyObject, App, ObservableObject, .body, QuipuApp, .body, AudioLevelMonitor, AudioLevels (+26 more)

### Community 26 - "ReportTemplate"
Cohesion: 0.05
Nodes (51): Content, ReportTemplate, ReportTemplateStore, BobAPIKeyField, .body, GeneralSettingsView, .body, .needsLocalSetup (+43 more)

### Community 28 - "MeetingApplicationAdapter contract"
Cohesion: 0.50
Nodes (4): AccessibilitySnapshotReader, MeetingApplicationAdapter contract, MeetingContextMonitor, TeamsAccessibilityAdapter

### Community 30 - "RuntimeSummary"
Cohesion: 0.13
Nodes (22): PermissionRow, .body, PermissionsSummary, .body, RecordingReadinessBanner, .body, RecordingSheetHeader, .body (+14 more)

### Community 31 - ".count"
Cohesion: 0.50
Nodes (3): .body, project, Int

### Community 32 - "AudioPreparationService"
Cohesion: 0.12
Nodes (13): AudioMergeService, MergeError, .errorDescription, noSources, String, URL, AudioPreparationService, PreparationError (+5 more)

### Community 33 - "MeetingAnalysisProvider"
Cohesion: 0.21
Nodes (10): MeetingAnalysisProvider, bob, claude, codex, .id, .name, Self, ReportTemplatePickerSheet (+2 more)

### Community 34 - "String"
Cohesion: 0.05
Nodes (67): Codable, Encoder, Hashable, Identifiable, .body, AudioFileValidation, AudioFileValidationStatus, empty (+59 more)

### Community 36 - "LocalizedError"
Cohesion: 0.12
Nodes (16): LocalizedError, RepositoryError, encodingFailed, .errorDescription, String, ProcessTimeoutError, .errorDescription, timedOut (+8 more)

### Community 37 - "TranscriptSegmentRow"
Cohesion: 0.33
Nodes (6): TranscriptSegmentRow, .actionButtons, .body, .speakerColor, .speakerLabel, .transcriptText

### Community 39 - ".transcribeSource"
Cohesion: 0.19
Nodes (11): LocalWhisperError, conversionFailed, .errorDescription, incompleteModel, invalidOutput, missingExecutable, missingModel, noAudio (+3 more)

### Community 41 - "ContentView"
Cohesion: 0.17
Nodes (13): ContentView, .alertBinding, .deletionConfirmationBinding, .filteredSessions, .projectSelection, .projectSessions, .sessionListEmptyState, .sessionSelection (+5 more)

### Community 43 - "MeetingTranscript"
Cohesion: 0.21
Nodes (12): MeetingTranscript, DiarizationTurn, LocalPyannoteDiarizationService, .scriptURL, Double, Int, String, URL (+4 more)

## Knowledge Gaps
- **232 isolated node(s):** `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection`, `allMeetings`, `current` (+227 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 319 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **1 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AppModel` connect `AppModel` to `View`, `MeetingProject`, `MeetingAnalysisProvider`, `String`, `AudioPreparationService`, `LocalMeetingRepository`, `LocalizedError`, `LocalRuntimeStatus`, `ContentView`, `ProjectContextDocument`, `.init`, `Foundation`, `CodexCLIMeetingAnalysisService`, `ReportExportService`, `.stopRecording`, `ReportTemplate`, `RuntimeSummary`?**
  _High betweenness centrality (0.239) - this node is a cross-community bridge._
- **Why does `MeetingSession` connect `AppModel` to `View`, `String`, `LocalMeetingRepository`, `String`, `ContentView`, `ProjectContextDocument`, `MeetingTranscript`, `TranscriptSourceMode`, `.analyzeSynchronously`, `AudioFileRow`, `CodexCLIMeetingAnalysisService`, `TranscriptContent`, `SessionRow`, `ReportExportService`, `SessionHeader`, `.stopRecording`, `.count`?**
  _High betweenness centrality (0.158) - this node is a cross-community bridge._
- **Why does `View` connect `View` to `MeetingProject`, `MeetingAnalysisProvider`, `TranscriptSegmentRow`, `ContentView`, `ProjectContextDocument`, `AppModel`, `TranscriptSourceMode`, `AudioFileRow`, `TranscriptContent`, `SessionDetailView.swift`, `SessionRow`, `SessionHeader`, `.stopRecording`, `ReportTemplate`, `RuntimeSummary`?**
  _High betweenness centrality (0.057) - this node is a cross-community bridge._
- **Are the 28 inferred relationships involving `AppModel` (e.g. with `.projectSelection` and `.projectSessions`) actually correct?**
  _`AppModel` has 28 INFERRED edges - model-reasoned connections that need verification._
- **Are the 11 inferred relationships involving `MeetingSession` (e.g. with `.filteredSessions` and `.body`) actually correct?**
  _`MeetingSession` has 11 INFERRED edges - model-reasoned connections that need verification._
- **What connects `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection` to the rest of the system?**
  _232 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `View` be split into smaller, more focused modules?**
  _Cohesion score 0.13763440860215054 - nodes in this community are weakly interconnected._