# Graph Report - Quipu  (2026-10-02)

## Corpus Check
- 44 files · ~44,939 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 5 file(s) not represented in the graph (top: (none) 1, .pbxproj 1, .xcworkspacedata 1)

## Summary
- 979 nodes · 2558 edges · 50 communities (45 shown, 5 thin omitted)
- Extraction: 86% EXTRACTED · 14% INFERRED · 0% AMBIGUOUS · INFERRED: 359 edges (avg confidence: 0.82)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `2777ab0a`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- View
- MeetingProject
- CodingKeys
- LocalMeetingRepository
- LocalRuntimeStatus
- MicrophoneCaptureService
- MeetingAnalysisService
- graphify skill (/graphify)
- SessionFilter
- .init
- TranscriptSegment
- MeetingSession
- TranscriptSourceMode
- SystemAudioStreamOutput
- Foundation
- .analyzeSynchronously
- AudioFileRow
- AppModel
- TranscriptContent
- SessionDetailView.swift
- SessionRow
- ReportTemplate
- .importAudio
- QuipuUITests
- SessionHeader
- .stopRecording
- PreferencesView.swift
- String
- MeetingApplicationAdapter contract
- Claude CLI report generation
- RuntimeSummary
- .body
- LocalizedError
- MeetingAnalysisProvider
- MeetingReport
- String
- FragmentedAudioWriter
- Void
- CaptureError
- String
- Sendable
- ContentView
- AudioCaptureService
- .diarizeLocally
- SessionDetailView
- MeetingTranscript
- ProcessingStage
- .refreshRecordingIndicators
- NewProjectSheet
- CalendarMeetingProvider

## God Nodes (most connected - your core abstractions)
1. `AppModel` - 153 edges
2. `MeetingSession` - 112 edges
3. `MeetingTranscript` - 48 edges
4. `ReportTemplate` - 43 edges
5. `LocalMeetingRepository` - 43 edges
6. `MeetingProject` - 36 edges
7. `MeetingReport` - 35 edges
8. `.body` - 35 edges
9. `TranscriptSegment` - 34 edges
10. `QuipuTests` - 34 edges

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

## Communities (50 total, 5 thin omitted)

### Community 0 - "View"
Cohesion: 0.13
Nodes (21): EmptyStateView, .body, ProjectContextDocumentView, .body, .sourceSessions, ProjectContextSectionsSheet, ProjectWorkspaceView, .body (+13 more)

### Community 1 - "MeetingProject"
Cohesion: 0.11
Nodes (19): .selectedHistoryDocument, CodingKeys, clientName, contextSections, id, isDefault, name, projectID (+11 more)

### Community 2 - "CodingKeys"
Cohesion: 0.11
Nodes (18): CodingKeys, commitments, date, decisions, duration, engine, executiveSummary, id (+10 more)

### Community 3 - "LocalMeetingRepository"
Cohesion: 0.08
Nodes (25): JSONDecoder, JSONEncoder, Quipu, LocalMeetingRepository, Bool, Data, FileManager, URL (+17 more)

### Community 4 - "LocalRuntimeStatus"
Cohesion: 0.08
Nodes (26): Equatable, Int32, KeychainService, String, AIProviderState, checking, loggedOut, missing (+18 more)

### Community 5 - "MicrophoneCaptureService"
Cohesion: 0.21
Nodes (7): MicrophoneCaptureService, .isMuted, AVAudioPCMBuffer, Bool, Float, URL, Void

### Community 6 - "MeetingAnalysisService"
Cohesion: 0.13
Nodes (10): BobShellMeetingAnalysisService, ClaudeCLIMeetingAnalysisService, ClaudeError, .errorDescription, invalidResponse, missingExecutable, CodexCLIMeetingAnalysisService, PassthroughDiarizationService (+2 more)

### Community 7 - "graphify skill (/graphify)"
Cohesion: 0.05
Nodes (48): Quipu AGENTS.md graphify project rules, /graphify add <url>, --watch (debounced auto-rebuild), Token reduction benchmark, FalkorDB export/push, MCP stdio server (--mcp), Neo4j export/push, Wiki export (--wiki) (+40 more)

### Community 8 - "SessionFilter"
Cohesion: 0.14
Nodes (14): ProjectWorkspacePage, current, history, .id, .symbol, .title, SessionFilter, active (+6 more)

### Community 9 - ".init"
Cohesion: 0.22
Nodes (6): Array, ProjectContextStore, ProjectStore, FileManager, URL, ReportTemplateStore

### Community 10 - "TranscriptSegment"
Cohesion: 0.10
Nodes (22): .plainText, SpeakerActivityEvent, SpeakerActivitySource, accessibility, captions, inferred, Double, TimeInterval (+14 more)

### Community 11 - "MeetingSession"
Cohesion: 0.05
Nodes (41): Codable, Hashable, Identifiable, AudioFileValidation, AudioFileValidationStatus, empty, .isUsable, .label (+33 more)

### Community 12 - "TranscriptSourceMode"
Cohesion: 0.20
Nodes (11): TranscriptSourceMode, both, bothDeduplicated, .detail, .id, microphoneOnly, systemOnly, .title (+3 more)

### Community 13 - "SystemAudioStreamOutput"
Cohesion: 0.14
Nodes (16): CMSampleBuffer, NSObject, AVAssetWriter, AVAssetWriterInput, Bool, Error, Float, String (+8 more)

### Community 14 - "Foundation"
Cohesion: 0.14
Nodes (10): Accelerate, AppKit, AVFoundation, Combine, CoreGraphics, Foundation, os, ScreenCaptureKit (+2 more)

### Community 15 - ".analyzeSynchronously"
Cohesion: 0.22
Nodes (9): escaping, Any, Process, ProcessCancellationToken, .wasCancelled, runCancellable(), Bool, unavailable (+1 more)

### Community 16 - "AudioFileRow"
Cohesion: 0.32
Nodes (6): AudioContent, .body, AudioFileRow, .body, .validationColor, .validationIcon

### Community 17 - "AppModel"
Cohesion: 0.13
Nodes (15): AppModel, .analysisProvider, .elapsed, .isBusy, .isFailure, .isRecording, .microphonePermissionGranted, .screenPermissionGranted (+7 more)

### Community 18 - "TranscriptContent"
Cohesion: 0.18
Nodes (12): Bool, Int, Never, Task, TranscriptContent, .body, TranscriptSegmentRow, .actionButtons (+4 more)

### Community 19 - "SessionDetailView.swift"
Cohesion: 0.25
Nodes (9): MergeRecordingPickerSheet, .body, ProcessingStateView, .body, SpeakerManagerSheet, .body, Void, TranscriptSegmentEditor (+1 more)

### Community 20 - "SessionRow"
Cohesion: 0.40
Nodes (5): SessionRow, .body, .statusColor, .statusIcon, Color

### Community 21 - "ReportTemplate"
Cohesion: 0.24
Nodes (10): ReportTemplate, ReportTemplateEditor, .body, ReportTemplatesSettingsView, .body, .selectedTemplate, UUID, Void (+2 more)

### Community 22 - ".importAudio"
Cohesion: 0.16
Nodes (8): App, QuipuApp, .body, Void, MenuBarView, .body, PreferencesView, Scene

### Community 23 - "QuipuUITests"
Cohesion: 0.25
Nodes (3): QuipuUITests, XCTest, XCTestCase

### Community 24 - "SessionHeader"
Cohesion: 0.29
Nodes (7): SessionHeader, .body, .participantsText, StatusBadge, .body, .color, Color

### Community 25 - ".stopRecording"
Cohesion: 0.21
Nodes (10): ObservableObject, AudioLevelMonitor, AudioLevels, CaptureSource, microphone, systemAudio, RecordingAudioLevels, Snapshot (+2 more)

### Community 26 - "PreferencesView.swift"
Cohesion: 0.07
Nodes (39): Content, BobAPIKeyField, .body, GeneralSettingsView, .body, .needsLocalSetup, HFTokenField, .body (+31 more)

### Community 27 - "String"
Cohesion: 0.17
Nodes (4): Error, FileManager, String, URL

### Community 28 - "MeetingApplicationAdapter contract"
Cohesion: 0.50
Nodes (4): AccessibilitySnapshotReader, MeetingApplicationAdapter contract, MeetingContextMonitor, TeamsAccessibilityAdapter

### Community 30 - "RuntimeSummary"
Cohesion: 0.13
Nodes (22): PermissionRow, .body, PermissionsSummary, .body, RecordingReadinessBanner, .body, RecordingSheetHeader, .body (+14 more)

### Community 31 - ".body"
Cohesion: 0.31
Nodes (7): .body, ProjectSidebar, .body, ProjectSidebarSelection, allMeetings, project, Int

### Community 32 - "LocalizedError"
Cohesion: 0.06
Nodes (34): LocalizedError, AudioMergeService, MergeError, .errorDescription, noSources, String, URL, PreparationError (+26 more)

### Community 33 - "MeetingAnalysisProvider"
Cohesion: 0.18
Nodes (12): MeetingAnalysisProvider, bob, claude, codex, .id, .name, Self, ReportTemplatePickerSheet (+4 more)

### Community 34 - "MeetingReport"
Cohesion: 0.08
Nodes (23): Encoder, .body, MeetingReport, .commitments, .decisions, .executiveSummary, .nextSteps, .risks (+15 more)

### Community 35 - "String"
Cohesion: 0.23
Nodes (13): ReportContent, .body, .failureMessage, .hasRecoverableAudio, .reportGroups, .reportSelection, .selectedGroup, .selectedRecord (+5 more)

### Community 36 - "FragmentedAudioWriter"
Cohesion: 0.19
Nodes (10): AVAudioFormat, AVAudioFramePosition, CMAudioFormatDescription, FragmentedAudioWriter, Any, AVAssetWriter, AVAssetWriterInput, Double (+2 more)

### Community 37 - "Void"
Cohesion: 0.21
Nodes (7): EditProjectSheet, .body, ProjectContextProviderSheet, .body, RenameSessionSheet, .body, Void

### Community 38 - "CaptureError"
Cohesion: 0.24
Nodes (8): AVAudioPCMBuffer, CaptureError, displayUnavailable, .errorDescription, microphoneUnavailable, screenRecordingDenied, writerFailed, String

### Community 39 - "String"
Cohesion: 0.14
Nodes (20): CodingKey, Decodable, CodingKeys, lastMessage, Envelope, LocalWhisperError, conversionFailed, .errorDescription (+12 more)

### Community 40 - "Sendable"
Cohesion: 0.22
Nodes (10): AudioCaptureStatus, SourceState, failed, inactive, .label, muted, recording, requestingPermission (+2 more)

### Community 41 - "ContentView"
Cohesion: 0.19
Nodes (12): ContentView, .alertBinding, .deletionConfirmationBinding, .filteredSessions, .projectSelection, .projectSessions, .sessionListEmptyState, .sessionSelection (+4 more)

### Community 42 - "AudioCaptureService"
Cohesion: 0.25
Nodes (4): AnyObject, AudioCaptureService, Bool, URL

### Community 43 - ".diarizeLocally"
Cohesion: 0.17
Nodes (12): AudioPreparationService, URL, DiarizationTurn, LocalPyannoteDiarizationService, .scriptURL, Double, Int, String (+4 more)

### Community 44 - "SessionDetailView"
Cohesion: 0.25
Nodes (8): CaseIterable, DetailTab, audio, report, .systemImage, transcript, SessionDetailView, .speakerChoices

### Community 46 - "ProcessingStage"
Cohesion: 0.33
Nodes (6): ProcessingStage, generatingReport, identifyingSpeakers, .label, preparingSources, transcribing

## Knowledge Gaps
- **230 isolated node(s):** `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection`, `allMeetings`, `current` (+225 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 318 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **5 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `AppModel` connect `AppModel` to `View`, `MeetingProject`, `LocalMeetingRepository`, `LocalRuntimeStatus`, `MeetingAnalysisService`, `.init`, `TranscriptSegment`, `MeetingSession`, `Foundation`, `ReportTemplate`, `.importAudio`, `.stopRecording`, `PreferencesView.swift`, `String`, `RuntimeSummary`, `.body`, `LocalizedError`, `MeetingAnalysisProvider`, `MeetingReport`, `String`, `Sendable`, `ContentView`, `AudioCaptureService`, `SessionDetailView`, `ProcessingStage`, `.refreshRecordingIndicators`?**
  _High betweenness centrality (0.239) - this node is a cross-community bridge._
- **Why does `MeetingSession` connect `MeetingSession` to `View`, `MeetingProject`, `LocalMeetingRepository`, `MeetingAnalysisService`, `TranscriptSegment`, `TranscriptSourceMode`, `.analyzeSynchronously`, `AudioFileRow`, `AppModel`, `SessionDetailView.swift`, `SessionRow`, `.importAudio`, `SessionHeader`, `.stopRecording`, `.body`, `MeetingReport`, `String`, `Void`, `Sendable`, `ContentView`, `AudioCaptureService`, `SessionDetailView`, `MeetingTranscript`?**
  _High betweenness centrality (0.159) - this node is a cross-community bridge._
- **Why does `View` connect `View` to `MeetingAnalysisProvider`, `String`, `Void`, `ContentView`, `MeetingSession`, `SessionDetailView`, `TranscriptSourceMode`, `NewProjectSheet`, `AudioFileRow`, `TranscriptContent`, `SessionDetailView.swift`, `SessionRow`, `ReportTemplate`, `.importAudio`, `SessionHeader`, `PreferencesView.swift`, `RuntimeSummary`, `.body`?**
  _High betweenness centrality (0.056) - this node is a cross-community bridge._
- **Are the 30 inferred relationships involving `AppModel` (e.g. with `.projectSelection` and `.projectSessions`) actually correct?**
  _`AppModel` has 30 INFERRED edges - model-reasoned connections that need verification._
- **Are the 11 inferred relationships involving `MeetingSession` (e.g. with `.filteredSessions` and `.body`) actually correct?**
  _`MeetingSession` has 11 INFERRED edges - model-reasoned connections that need verification._
- **What connects `.alertBinding`, `.deletionConfirmationBinding`, `.sessionSelection` to the rest of the system?**
  _230 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `View` be split into smaller, more focused modules?**
  _Cohesion score 0.12666666666666668 - nodes in this community are weakly interconnected._