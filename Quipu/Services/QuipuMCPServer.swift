import Foundation

/// Local read-only MCP server. It never returns audio, API keys, or paths outside Application Support.
enum QuipuMCPServer {
    static let enabledKey = "mcpServerEnabled"

    static func runStdio(
        defaults: UserDefaults = .standard,
        sessionsRoot: URL? = nil,
        projectsURL: URL? = nil,
        contextsURL: URL? = nil
    ) -> Never {
        if defaults.object(forKey: enabledKey) as? Bool != true {
            FileHandle.standardError.write(Data("Quipu MCP is off. Enable it in Settings → Transcription.\n".utf8))
            exit(2)
        }
        let archive = QuipuMCPArchive(sessionsRoot: sessionsRoot, projectsURL: projectsURL, contextsURL: contextsURL)
        while let line = readLine(strippingNewline: true) {
            guard !line.isEmpty, let data = line.data(using: .utf8),
                  let request = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            if let response = handle(request, archive: archive),
               let encoded = try? JSONSerialization.data(withJSONObject: response),
               let text = String(data: encoded, encoding: .utf8) {
                print(text)
                fflush(stdout)
            }
        }
        exit(0)
    }

    static func handle(_ request: [String: Any], archive: QuipuMCPArchive) -> [String: Any]? {
        let id = request["id"]
        let method = request["method"] as? String ?? ""
        if method.hasPrefix("notifications/") { return nil }
        switch method {
        case "initialize":
            return result(id, [
                "protocolVersion": "2024-11-05",
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": "Quipu", "version": "1.0"]
            ])
        case "tools/list":
            return result(id, ["tools": tools])
        case "tools/call":
            let params = request["params"] as? [String: Any] ?? [:]
            let name = params["name"] as? String ?? ""
            let arguments = params["arguments"] as? [String: Any] ?? [:]
            do {
                let text = try archive.call(name, arguments: arguments)
                return result(id, ["content": [["type": "text", "text": text]], "isError": false])
            } catch {
                return result(id, ["content": [["type": "text", "text": error.localizedDescription]], "isError": true])
            }
        case "ping":
            return result(id, [:])
        default:
            return ["jsonrpc": "2.0", "id": id as Any, "error": ["code": -32601, "message": "Method not found"]]
        }
    }

    private static func result(_ id: Any?, _ value: [String: Any]) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id as Any, "result": value]
    }

    static let tools: [[String: Any]] = [
        tool("list_sessions", "List saved meetings without audio or file paths."),
        tool("list_projects", "List projects."),
        tool("get_transcript", "Read a meeting transcript.", ["session_id": "Meeting UUID"]),
        tool("get_reports", "Read generated reports for a meeting.", ["session_id": "Meeting UUID"]),
        tool("get_notes", "Read personal notes for a meeting.", ["session_id": "Meeting UUID"]),
        tool("get_questions", "Read saved questions and answers for a meeting.", ["session_id": "Meeting UUID"]),
        tool("get_project_context", "Read the current living context for a project.", ["project_id": "Project UUID"]),
        tool("search_text", "Search transcripts, notes, reports, and questions.", ["query": "Text to find"])
    ]

    private static func tool(_ name: String, _ description: String, _ properties: [String: String] = [:]) -> [String: Any] {
        [
            "name": name,
            "description": description,
            "inputSchema": [
                "type": "object",
                "properties": properties.mapValues { ["type": "string", "description": $0] },
                "required": Array(properties.keys)
            ]
        ]
    }
}

struct QuipuMCPArchive {
    let sessionsRoot: URL
    let projectsURL: URL
    let contextsURL: URL

    init(sessionsRoot: URL? = nil, projectsURL: URL? = nil, contextsURL: URL? = nil) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL.applicationSupportDirectory
        let quipu = support.appendingPathComponent("Quipu", isDirectory: true)
        self.sessionsRoot = sessionsRoot ?? quipu.appendingPathComponent("Sessions", isDirectory: true)
        self.projectsURL = projectsURL ?? quipu.appendingPathComponent("projects.json")
        self.contextsURL = contextsURL ?? quipu.appendingPathComponent("project-contexts.json")
    }

    func call(_ name: String, arguments: [String: Any]) throws -> String {
        switch name {
        case "list_sessions":
            return try json(sessions().map(Self.summary))
        case "list_projects":
            return try json(projects().map { ["id": $0.id.uuidString, "name": $0.name, "client": $0.clientName ?? ""] })
        case "get_transcript":
            let session = try session(arguments)
            return session.transcript?.plainText ?? ""
        case "get_reports":
            let session = try session(arguments)
            return try json(session.reportRecords.map {
                ["template": $0.templateName, "generatedAt": ISO8601DateFormatter().string(from: $0.generatedAt),
                 "sections": $0.report.sections.map { ["title": $0.title, "text": $0.text, "items": $0.items] }]
            })
        case "get_notes":
            return try session(arguments).personalNotes ?? ""
        case "get_questions":
            let session = try session(arguments)
            return try json((session.questions ?? []).map { item -> [String: String] in
                let answer: String
                switch item.state {
                case .answered(let text): answer = text
                case .failed(let text): answer = text
                case .pending: answer = ""
                }
                return ["question": item.question, "answer": answer]
            })
        case "get_project_context":
            guard let raw = arguments["project_id"] as? String, let id = UUID(uuidString: raw) else {
                throw MCPFailure.missing("project_id")
            }
            let history = ProjectContextStore(url: contextsURL).load()
            guard let document = history[id]?.first else { return "" }
            return document.report.sections.map { section in
                let body = section.kind == .text ? section.text : section.items.map { "- \($0)" }.joined(separator: "\n")
                return "\(section.title)\n\(body)"
            }.joined(separator: "\n\n")
        case "search_text":
            guard let query = arguments["query"] as? String, !query.isEmpty else { throw MCPFailure.missing("query") }
            let hits = sessions().compactMap { session -> [String: String]? in
                let haystack = [
                    session.title,
                    session.personalNotes ?? "",
                    session.transcript?.plainText ?? "",
                    session.reportRecords.flatMap { $0.report.sections.map { $0.text + $0.items.joined() } }.joined(separator: "\n"),
                    (session.questions ?? []).map(\.question).joined(separator: "\n")
                ].joined(separator: "\n")
                guard haystack.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil else { return nil }
                return ["id": session.id.uuidString, "title": session.title]
            }
            return try json(hits)
        default:
            throw MCPFailure.unknown(name)
        }
    }

    private func session(_ arguments: [String: Any]) throws -> MeetingSession {
        guard let raw = arguments["session_id"] as? String, let id = UUID(uuidString: raw) else {
            throw MCPFailure.missing("session_id")
        }
        guard let session = sessions().first(where: { $0.id == id }) else { throw MCPFailure.notFound }
        return session
    }

    private func sessions() -> [MeetingSession] {
        let folders = (try? FileManager.default.contentsOfDirectory(at: sessionsRoot, includingPropertiesForKeys: nil)) ?? []
        return folders.compactMap { folder -> MeetingSession? in
            guard UUID(uuidString: folder.lastPathComponent) != nil else { return nil }
            let metadataURL = folder.appendingPathComponent("metadata.json")
            guard var session = decode(MeetingSession.self, from: metadataURL) else { return nil }
            session.transcript = decode(MeetingTranscript.self, from: folder.appendingPathComponent("transcript.json"))
            return session
        }.sorted { $0.startedAt > $1.startedAt }
    }

    private func projects() -> [MeetingProject] {
        ProjectStore(url: projectsURL).load()
    }

    private static func summary(_ session: MeetingSession) -> [String: String] {
        [
            "id": session.id.uuidString,
            "title": session.title,
            "projectID": (session.projectID ?? MeetingProject.defaultID).uuidString,
            "startedAt": ISO8601DateFormatter().string(from: session.startedAt),
            "status": session.status.rawValue
        ]
    }

    private func decode<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    private func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        decode(type, from: url)
    }

    private func json(_ value: Any) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }

    enum MCPFailure: LocalizedError {
        case missing(String)
        case notFound
        case unknown(String)
        var errorDescription: String? {
            switch self {
            case .missing(let key): "Missing \(key)."
            case .notFound: "Meeting not found."
            case .unknown(let name): "Unknown tool \(name)."
            }
        }
    }
}
