# Synthetic library baseline

Measured November 21, 2026 on an arm64 Mac running macOS 27.0.1 with Xcode 27.2. Values are single test-run observations, not service-level guarantees. Synthetic text contains no user meetings.

| Operation | Dataset | Observation |
| --- | --- | --- |
| Open repository and decode sessions | 1,000 meetings, 25 short transcript segments each | 0.253 s |
| Build search index after loading | Same dataset | 0.054 s |
| Save a renamed session | Same dataset, warm repository cache | 0.0023 s |
| Resident memory change after load and indexing | Same dataset, isolated test process | Approximately 12.6 MB |
| Build search index | 1,000 meetings, 100 short transcript segments each | 0.23–0.26 s; approximately 7.1 MB of UTF-8 indexed text |

`SessionSearchIndexTests` constructs the datasets locally, tests repository loading and saving, and prints timings. Resident-memory change is process-wide and includes allocation and caching effects; the indexed UTF-8 size is not total memory usage. The test does not measure UI launch, long recordings, live streaming, report generation, repeated indexing during editing, cold disk caches, or other Mac hardware. No performance threshold is enforced because hardware and load vary.

The index still rebuilds when the session collection changes, and all session transcripts are loaded into memory. This baseline does not justify a storage migration by itself; benchmark realistic long transcripts and repeated updates before deciding whether lazy loading or incremental indexing is needed.
