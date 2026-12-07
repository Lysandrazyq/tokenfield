import Foundation

public struct ClaudeCodeSessionSnapshot: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let workspaceName: String?
    public let model: String?
    public let stepCount: Int
    public let startedAt: Date?
    public let lastActivityAt: Date?
    public let activities: [CodexActivity]
    private let recordedPhase: CodexTaskPhase

    public init(
        id: String,
        title: String,
        workspaceName: String?,
        model: String?,
        stepCount: Int,
        startedAt: Date? = nil,
        lastActivityAt: Date?,
        activities: [CodexActivity],
        phase: CodexTaskPhase
    ) {
        self.id = id
        self.title = title
        self.workspaceName = workspaceName
        self.model = model
        self.stepCount = stepCount
        self.startedAt = startedAt
        self.lastActivityAt = lastActivityAt
        self.activities = activities
        self.recordedPhase = phase
    }

    public func phase(at now: Date) -> CodexTaskPhase {
        if recordedPhase == .running, let lastActivityAt, now.timeIntervalSince(lastActivityAt) > 120 {
            return .quiet
        }
        return recordedPhase
    }

    public var agentSummary: AgentSessionSummary {
        AgentSessionSummary(
            id: id,
            source: .claudeCode,
            title: title,
            workspaceName: workspaceName,
            model: model,
            stepCount: stepCount,
            startedAt: startedAt,
            lastActivityAt: lastActivityAt,
            activities: activities,
            phase: recordedPhase,
            quietTimeout: 120
        )
    }
}

public struct ClaudeCodeMonitorSnapshot: Equatable, Sendable {
    public let sessions: [ClaudeCodeSessionSnapshot]
    public let scannedAt: Date
    public let warnings: Int

    public init(sessions: [ClaudeCodeSessionSnapshot], scannedAt: Date, warnings: Int) {
        self.sessions = sessions
        self.scannedAt = scannedAt
        self.warnings = warnings
    }
}

public enum ClaudeCodeLogIssue: Error, LocalizedError {
    case missingData

    public var errorDescription: String? {
        "所选目录里没有 Claude Code 会话记录（projects 文件夹）。请选择 ~/.claude 目录。"
    }
}

/// Passive, metadata-only Claude Code telemetry reader (`~/.claude/projects/*/*.jsonl`).
/// Never retains user prompts, raw shell commands, or tool outputs.
public actor ClaudeCodeLogReader: AgentTelemetryProvider {
    public nonisolated let source: DevTaskSource = .claudeCode

    private struct FileCacheEntry {
        let fileNumber: UInt64?
        let size: UInt64
        let modified: Date?
        let snapshot: ClaudeCodeSessionSnapshot
    }

    private let root: URL
    private let projectsDirectory: URL
    private let tailBytes: UInt64 = 196_608
    private let maxLineBytes = 262_144
    private var fileCache: [String: FileCacheEntry] = [:]

    public init(rootURL: URL) {
        let resolved = rootURL.standardizedFileURL.resolvingSymlinksInPath()
        self.root = resolved
        if resolved.lastPathComponent == "projects" {
            self.projectsDirectory = resolved
        } else {
            self.projectsDirectory = resolved.appendingPathComponent("projects", isDirectory: true)
        }
    }

    public func readSessionSummaries(now: Date) async throws -> [AgentSessionSummary] {
        try refresh(now: now).sessions.map(\.agentSummary)
    }

    /// Returns directories and recent active log files suitable for kqueue watching.
    public func watchTargets() -> [URL] {
        let fm = FileManager.default
        var targets: [URL] = [root]
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: projectsDirectory.path, isDirectory: &isDir),
              isDir.boolValue, !isLink(projectsDirectory), allowed(projectsDirectory) else {
            return targets
        }
        targets.append(projectsDirectory)
        let recentFiles = discoverSessionFiles(limit: 4)
        for item in recentFiles {
            targets.append(item.url.deletingLastPathComponent())
            targets.append(item.url)
        }
        return targets
    }

    public func refresh(now requestedNow: Date? = nil) throws -> ClaudeCodeMonitorSnapshot {
        try Task.checkCancellation()
        let now = requestedNow ?? Date()
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: projectsDirectory.path, isDirectory: &isDir),
              isDir.boolValue, !isLink(projectsDirectory), allowed(projectsDirectory) else {
            throw ClaudeCodeLogIssue.missingData
        }

        let candidates = discoverSessionFiles(limit: 16)
        var sessions: [ClaudeCodeSessionSnapshot] = []
        var warnings = 0
        var livePaths: Set<String> = []

        for item in candidates {
            try Task.checkCancellation()
            let key = item.url.path
            livePaths.insert(key)
            if let attrs = try? fm.attributesOfItem(atPath: key),
               let size = (attrs[.size] as? NSNumber)?.uint64Value {
                let mod = attrs[.modificationDate] as? Date
                // A replaced log can retain its size and mtime; only reuse the same file's snapshot.
                let fileNumber = (attrs[.systemFileNumber] as? NSNumber)?.uint64Value
                if let fileNumber, let cached = fileCache[key],
                   cached.fileNumber == fileNumber, cached.size == size, cached.modified == mod {
                    sessions.append(cached.snapshot)
                    continue
                }
                if let parsed = parseSessionFile(at: item.url, projectFolderName: item.projectFolder, now: now) {
                    fileCache[key] = FileCacheEntry(fileNumber: fileNumber, size: size, modified: mod, snapshot: parsed)
                    sessions.append(parsed)
                } else {
                    warnings += 1
                }
            } else {
                warnings += 1
            }
        }
        fileCache = fileCache.filter { livePaths.contains($0.key) }

        sessions.sort { ($0.lastActivityAt ?? .distantPast) > ($1.lastActivityAt ?? .distantPast) }
        if sessions.count > 24 { sessions = Array(sessions.prefix(24)) }
        return ClaudeCodeMonitorSnapshot(sessions: sessions, scannedAt: now, warnings: warnings)
    }

    private func discoverSessionFiles(limit: Int) -> [(url: URL, projectFolder: String, modified: Date)] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey]
        guard let projectDirs = try? fm.contentsOfDirectory(at: projectsDirectory, includingPropertiesForKeys: keys) else {
            return []
        }
        var files: [(url: URL, projectFolder: String, modified: Date)] = []
        for dir in projectDirs {
            guard !isLink(dir), allowed(dir),
                  let values = try? dir.resourceValues(forKeys: Set(keys)),
                  values.isDirectory == true else { continue }
            guard let children = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys) else { continue }
            for file in children where file.pathExtension == "jsonl" {
                guard !isLink(file), allowed(file),
                      let fValues = try? file.resourceValues(forKeys: Set(keys)),
                      fValues.isDirectory != true else { continue }
                let mod = fValues.contentModificationDate ?? .distantPast
                files.append((file, dir.lastPathComponent, mod))
            }
        }
        files.sort { $0.modified > $1.modified }
        return Array(files.prefix(limit))
    }

    private func parseSessionFile(at url: URL, projectFolderName: String, now: Date) -> ClaudeCodeSessionSnapshot? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = (attrs[.size] as? NSNumber)?.uint64Value,
              let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        let offset = size > tailBytes ? size - tailBytes : 0
        try? handle.seek(toOffset: offset)
        guard let data = try? handle.readToEnd() else { return nil }

        var lines = data.split(separator: 10)
        if offset > 0, !lines.isEmpty { lines.removeFirst() }

        var sessionID = url.deletingPathExtension().lastPathComponent
        var customTitle: String?
        var summaryTitle: String?
        var workspaceName: String?
        var modelName: String?
        var currentTurnStartedAt: Date?
        var earliestTailAt: Date?
        var lastActivityAt: Date?
        var activities: [CodexActivity] = []
        var stepCount = 0

        var pendingToolIDs: Set<String> = []
        var pendingInputIDs: Set<String> = []
        var lastStopReason: String?
        var lastLifecycleWasUserPrompt = false

        for segment in lines {
            guard segment.count <= maxLineBytes,
                  let obj = try? JSONSerialization.jsonObject(with: Data(segment)) as? [String: Any] else { continue }

            let type = obj["type"] as? String
            if let sid = obj["sessionId"] as? String, !sid.isEmpty {
                sessionID = String(sid.prefix(160))
            }
            if let cwd = obj["cwd"] as? String, !cwd.isEmpty {
                let name = URL(fileURLWithPath: cwd).lastPathComponent
                if !name.isEmpty { workspaceName = String(name.prefix(120)) }
            }
            if let reqModel = obj["requestedModel"] as? String, !reqModel.isEmpty {
                modelName = String(reqModel.prefix(120))
            }

            if type == "custom-title", let t = (obj["customTitle"] as? String) ?? (obj["title"] as? String), !t.isEmpty {
                customTitle = String(t.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
                continue
            }
            if type == "summary", let s = obj["summary"] as? String, !s.isEmpty {
                summaryTitle = String(s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
                continue
            }

            let stamp = (obj["timestamp"] as? String).flatMap(AntigravityLogReader.parseTimestamp)
            if let stamp, stamp <= now.addingTimeInterval(30) {
                if earliestTailAt == nil || stamp < earliestTailAt! {
                    earliestTailAt = stamp
                }
                if lastActivityAt == nil || stamp > lastActivityAt! {
                    lastActivityAt = stamp
                }
            }

            guard let message = obj["message"] as? [String: Any] else { continue }
            if let msgModel = message["model"] as? String, !msgModel.isEmpty {
                modelName = String(msgModel.prefix(120))
            }

            if type == "user" {
                let contentItems = message["content"] as? [[String: Any]] ?? []
                let toolResults = contentItems.filter { ($0["type"] as? String) == "tool_result" }
                if !toolResults.isEmpty {
                    for result in toolResults {
                        if let useID = result["tool_use_id"] as? String {
                            pendingToolIDs.remove(useID)
                            pendingInputIDs.remove(useID)
                        }
                    }
                    lastLifecycleWasUserPrompt = false
                } else if let stamp, stamp <= now.addingTimeInterval(30) {
                    stepCount += 1
                    currentTurnStartedAt = stamp
                    pendingToolIDs.removeAll()
                    pendingInputIDs.removeAll()
                    lastStopReason = nil
                    lastLifecycleWasUserPrompt = true
                    appendActivity(.started, at: stamp, module: "Claude Code · 新指令", detail: "已接收任务并开始处理", to: &activities)
                }
            } else if type == "assistant" {
                lastLifecycleWasUserPrompt = false
                if let stopReason = message["stop_reason"] as? String {
                    lastStopReason = stopReason
                    if stopReason == "end_turn" || stopReason == "stop_sequence" {
                        pendingToolIDs.removeAll()
                        pendingInputIDs.removeAll()
                    }
                }
                let contentItems = message["content"] as? [[String: Any]] ?? []
                var emittedForLine = false
                for item in contentItems {
                    guard let blockType = item["type"] as? String else { continue }
                    if blockType == "tool_use", let name = item["name"] as? String, !name.isEmpty {
                        stepCount += 1
                        let useID = item["id"] as? String
                        if let useID, !useID.isEmpty {
                            pendingToolIDs.insert(useID)
                            if name == "AskUserQuestion" {
                                pendingInputIDs.insert(useID)
                            }
                        }
                        if let stamp, stamp <= now.addingTimeInterval(30) {
                            let described = Self.describeToolUse(name: name, input: item["input"] as? [String: Any] ?? [:])
                            appendActivity(described.kind, at: stamp, module: described.module, detail: described.detail, to: &activities)
                            emittedForLine = true
                        }
                    } else if blockType == "thinking", let stamp, stamp <= now.addingTimeInterval(30), !emittedForLine {
                        appendActivity(.thinking, at: stamp, module: "Claude Code · 深度思考", detail: "正在分析问题与规划步骤", to: &activities)
                        emittedForLine = true
                    } else if blockType == "text", let stamp, stamp <= now.addingTimeInterval(30), !emittedForLine {
                        appendActivity(.message, at: stamp, module: "Claude Code · 生成回复", detail: "正在输出回复与总结", to: &activities)
                        emittedForLine = true
                    }
                }
            }
        }

        guard lastActivityAt != nil || !activities.isEmpty else { return nil }

        let fallbackWorkspace = workspaceName ?? Self.inferWorkspaceName(fromProjectFolder: projectFolderName)
        let resolvedTitle = customTitle ?? summaryTitle ?? fallbackWorkspace ?? "Claude Code 会话"

        let phase: CodexTaskPhase
        if !pendingInputIDs.isEmpty {
            phase = .waitingForInput
        } else if lastStopReason == "end_turn" || lastStopReason == "stop_sequence" {
            phase = .completed
        } else if !pendingToolIDs.isEmpty || lastLifecycleWasUserPrompt || lastStopReason == "tool_use" {
            phase = .running
        } else if let last = lastActivityAt, now.timeIntervalSince(last) <= 25 {
            phase = .running
        } else if !activities.isEmpty {
            phase = .completed
        } else {
            phase = .unknown
        }

        return ClaudeCodeSessionSnapshot(
            id: String(sessionID.prefix(160)),
            title: String(resolvedTitle.prefix(160)),
            workspaceName: fallbackWorkspace,
            model: modelName,
            stepCount: max(stepCount, activities.count),
            startedAt: currentTurnStartedAt ?? earliestTailAt,
            lastActivityAt: lastActivityAt,
            activities: activities,
            phase: phase
        )
    }

    private func appendActivity(_ kind: CodexActivity.Kind, at date: Date, module: String, detail: String, to list: inout [CodexActivity]) {
        let item = CodexActivity(timestamp: date, kind: kind, module: module, detail: detail)
        if !list.contains(item) { list.append(item) }
        list.sort { $0.timestamp < $1.timestamp }
        if list.count > 8 { list.removeFirst(list.count - 8) }
    }

    private func allowed(_ url: URL) -> Bool {
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path
        return path == root.path || path.hasPrefix(root.path + "/")
    }

    private func isLink(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true
    }

    public static func inferWorkspaceName(fromProjectFolder folder: String) -> String? {
        let trimmed = folder.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.split(separator: "-")
        guard let last = parts.last, !last.isEmpty else { return nil }
        return String(last.prefix(80))
    }

    private static func describeToolUse(name rawName: String, input: [String: Any]) -> (kind: CodexActivity.Kind, module: String, detail: String) {
        let name = String(rawName.prefix(80))
        let lower = name.lowercased()

        if lower == "askuserquestion" {
            return (.tool, "Claude Code · 交互确认", "等待你确认或选择方案")
        }
        if lower.hasPrefix("mcp__") {
            let parts = name.dropFirst(5).split(separator: "_", maxSplits: 1, omittingEmptySubsequences: true)
            let server = parts.first.map(String.init) ?? "MCP"
            let tool = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: CharacterSet(charactersIn: "_")) : name
            return (.tool, "MCP · \(server)", "正在调用 \(tool)")
        }
        if lower == "bash" {
            if let desc = input["description"] as? String, !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return (.command, "Claude Code · Bash", String(desc.trimmingCharacters(in: .whitespacesAndNewlines).prefix(90)))
            }
            return (.command, "Claude Code · Bash", "正在执行终端命令")
        }
        if lower == "edit" || lower == "multiedit" || lower == "write" || lower == "notebookedit" {
            if let path = (input["file_path"] as? String) ?? (input["notebook_path"] as? String), !path.isEmpty {
                let file = URL(fileURLWithPath: path).lastPathComponent
                return (.fileChange, "Claude Code · \(name)", "正在修改 \(file)")
            }
            return (.fileChange, "Claude Code · \(name)", "正在修改工作区文件")
        }
        if lower == "read" {
            if let path = input["file_path"] as? String, !path.isEmpty {
                let file = URL(fileURLWithPath: path).lastPathComponent
                return (.tool, "Claude Code · Read", "正在读取 \(file)")
            }
            return (.tool, "Claude Code · Read", "正在读取文件")
        }
        if lower == "grep" || lower == "glob" {
            return (.tool, "Claude Code · \(name)", "正在检索工作区代码与文件")
        }
        if lower == "agent" || lower == "task" {
            if let desc = input["description"] as? String, !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return (.tool, "Claude Code · 子代理", "委派：\(String(desc.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64)))")
            }
            return (.tool, "Claude Code · 子代理", "正在委派子代理执行任务")
        }
        if lower == "webfetch" || lower == "websearch" {
            return (.tool, "Claude Code · 联网检索", "正在检索外部资料")
        }
        return (.tool, "Claude Code · \(name)", "正在调用 \(name)")
    }
}
