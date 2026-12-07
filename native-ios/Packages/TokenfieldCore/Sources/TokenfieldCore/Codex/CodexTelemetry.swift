import Foundation

public enum CodexTaskPhase: String, Codable, Sendable {
    case running, waitingForApproval, waitingForInput, completed, stopped, quiet, unknown
}

public struct CodexActivity: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case started, command, fileChange, tool, message, thinking, compaction, completed, stopped
        case planning, fileLookup, webSearch, viewingImage, collaboration, waitingForTool, reviewing, toolFailed

        public var capsuleLabel: String? {
            switch self {
            case .command: return "执行命令"
            case .fileChange: return "修改文件"
            case .tool: return "调用工具"
            case .message: return "生成中"
            case .thinking: return "推理中"
            case .compaction: return "整理上下文"
            case .planning: return "制定计划"
            case .fileLookup: return "查阅文件"
            case .webSearch: return "联网检索"
            case .viewingImage: return "查看图片"
            case .collaboration: return "子任务协作"
            case .waitingForTool: return "等待工具"
            case .reviewing: return "自动审批"
            case .toolFailed: return "工具失败"
            case .started, .completed, .stopped: return nil
            }
        }
    }
    public let timestamp: Date
    public let kind: Kind
    public let module: String?
    public let detail: String?
    public var id: String { "\(timestamp.timeIntervalSince1970)-\(kind.rawValue)-\(module ?? "")" }

    public init(timestamp: Date, kind: Kind, module: String? = nil, detail: String? = nil) {
        self.timestamp = timestamp
        self.kind = kind
        self.module = module
        self.detail = detail
    }
}

public struct CodexTokens: Codable, Equatable, Sendable {
    public let input: Int64?
    public let cachedInput: Int64?
    public let output: Int64?
    public let reasoningOutput: Int64?
    public let total: Int64?
}

public struct CodexQuotaWindow: Codable, Equatable, Sendable {
    public let usedPercent: Double
    public let durationMinutes: Int
    public let resetsAt: Date

    public func remainingPercent(at now: Date) -> Double? {
        now < resetsAt ? max(0, 100 - usedPercent) : nil
    }
}

public struct CodexQuotaSnapshot: Codable, Equatable, Sendable {
    static let maximumReportAge: TimeInterval = 300
    public let reportedAt: Date
    public let limitID: String?
    public let plan: String?
    public let primary: CodexQuotaWindow?
    public let secondary: CodexQuotaWindow?
    public func isStale(at now: Date) -> Bool {
        now.timeIntervalSince(reportedAt) > Self.maximumReportAge || reportedAt.timeIntervalSince(now) > 30
    }
}

public struct CodexSessionSnapshot: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let project: String?
    public let model: String?
    public let startedAt: Date?
    public let lastActivityAt: Date?
    public let tokens: CodexTokens?
    public let quota: CodexQuotaSnapshot?
    public let activities: [CodexActivity]
    private let recordedPhase: CodexTaskPhase

    public func phase(at now: Date) -> CodexTaskPhase {
        if recordedPhase == .running, let lastActivityAt, now.timeIntervalSince(lastActivityAt) > 90 { return .quiet }
        return recordedPhase
    }

    fileprivate init(id: String, title: String, project: String?, model: String?, startedAt: Date? = nil, lastActivityAt: Date?,
                     tokens: CodexTokens?, quota: CodexQuotaSnapshot?, activities: [CodexActivity], phase: CodexTaskPhase) {
        self.id = id; self.title = title; self.project = project; self.model = model
        self.startedAt = startedAt; self.lastActivityAt = lastActivityAt; self.tokens = tokens; self.quota = quota
        self.activities = activities; recordedPhase = phase
    }

    func withGuardianReview(_ review: CodexSessionSnapshot) -> Self {
        guard recordedPhase == .running, let reviewStart = review.startedAt, let reviewTime = review.lastActivityAt,
              reviewStart >= (startedAt ?? .distantPast),
              reviewStart >= (activities.last?.timestamp ?? .distantPast) else { return self }
        let activity = CodexActivity(timestamp: reviewTime, kind: .reviewing,
                                     module: "Codex · 自动审批", detail: "正在自动审核授权请求")
        return Self(id: id, title: title, project: project, model: model, startedAt: startedAt,
                    lastActivityAt: max(lastActivityAt ?? .distantPast, reviewTime), tokens: tokens, quota: quota,
                    activities: Array((activities + [activity]).suffix(8)), phase: recordedPhase)
    }
}

/// Stores only telemetry. Prompt, reasoning, commands and tool results never enter a snapshot.
public struct CodexTelemetryAccumulator: Sendable {
    private(set) var id: String
    private(set) var isGuardianReview = false
    private(set) var guardianParentID: String?
    private var project: String?
    private var model: String?
    private var startedAt: Date?
    private var lastActivity: Date?
    private var state = CodexTaskPhase.unknown
    private var lifecycleAt = Date.distantPast
    private var lastStartAt: Date?
    private var turnID: String?
    private var tokens: CodexTokens?
    private var quota: CodexQuotaSnapshot?
    private var activities: [CodexActivity] = []
    private var recentReasoningIDs: [String] = []
    private struct PendingRequest: Sendable { let phase: CodexTaskPhase; let timestamp: Date }
    private var pendingRequests: [String: PendingRequest] = [:]
    private var resolvedRequests: [String: Date] = [:]
    public private(set) var malformedLineCount = 0

    public init(fileID: String) { id = String(fileID.prefix(160)) }

    /// Live readers pass their observation time before quota watermarks advance.
    /// Omitting it supports offline parsing of historical fixtures.
    public mutating func consume(line: Data, observedAt now: Date? = nil) {
        guard !line.isEmpty else { return }
        guard let record = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let type = record["type"] as? String, let payload = record["payload"] as? [String: Any] else {
            malformedLineCount += 1; return
        }
        if type == "session_meta" {
            if let value = payload["id"] as? String, !value.isEmpty { id = String(value.prefix(160)) }
            if let cwd = payload["cwd"] as? String { project = String(cwd.prefix(2048)) }
            let subagent = (payload["source"] as? [String: Any])?["subagent"] as? [String: Any]
            isGuardianReview = payload["thread_source"] as? String == "guardian_review" || subagent?["other"] as? String == "guardian"
            if isGuardianReview, let parent = payload["parent_thread_id"] as? String, !parent.isEmpty, parent.count <= 160 {
                guardianParentID = parent
            } else {
                guardianParentID = nil
            }
            if let ts = (payload["timestamp"] as? String) ?? (record["timestamp"] as? String),
               let stamp = (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(ts))
                ?? (try? Date.ISO8601FormatStyle().parse(ts)),
               now.map({ stamp <= $0 }) ?? true {
                if startedAt == nil || stamp < startedAt! { startedAt = stamp }
            }
            return
        }
        guard let timestamp = record["timestamp"] as? String,
              let stamp = (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(timestamp))
                ?? (try? Date.ISO8601FormatStyle().parse(timestamp)) else { return }
        guard now.map({ stamp <= $0 }) ?? true else { return }
        if type == "turn_context" {
            if let value = payload["model"] as? String { model = String(value.prefix(120)) }
            return
        }
        if type == "event_msg", let event = payload["type"] as? String {
            switch event {
            case "task_started":
                let startedID = payload["turn_id"] as? String
                guard stamp >= lifecycleAt,
                      startedID == nil || startedID != turnID,
                      stamp != lastStartAt || startedID != turnID else { return }
                lifecycleAt = stamp; lastStartAt = stamp; turnID = startedID; state = .running
                pendingRequests.removeAll()
                resolvedRequests.removeAll()
                activity(.started, at: stamp)
            case "task_complete", "turn_aborted", "task_aborted":
                let completedID = payload["turn_id"] as? String
                guard stamp >= lifecycleAt, turnID == nil || completedID == nil || completedID == turnID else { return }
                if turnID == nil { turnID = completedID }
                lifecycleAt = stamp; state = event == "task_complete" ? .completed : .stopped
                pendingRequests.removeAll()
                activity(event == "task_complete" ? .completed : .stopped, at: stamp)
            case "token_count":
                guard now.map({ stamp <= $0 }) ?? true else { return }
                if let info = payload["info"] as? [String: Any], let usage = info["total_token_usage"] as? [String: Any] {
                    let value = CodexTokens(input: Self.count(usage["input_tokens"]), cachedInput: Self.count(usage["cached_input_tokens"]),
                        output: Self.count(usage["output_tokens"]), reasoningOutput: Self.count(usage["reasoning_output_tokens"]), total: Self.count(usage["total_tokens"]))
                    if value.input != nil || value.output != nil || value.total != nil { tokens = value }
                }
                if let limits = payload["rate_limits"] as? [String: Any],
                   limits["limit_id"] as? String == nil || limits["limit_id"] as? String == "codex" {
                    let primary = Self.window(limits["primary"]), secondary = Self.window(limits["secondary"])
                    if primary != nil || secondary != nil, quota == nil || stamp >= quota!.reportedAt {
                        quota = CodexQuotaSnapshot(reportedAt: stamp, limitID: limits["limit_id"] as? String,
                            plan: limits["plan_type"] as? String, primary: primary, secondary: secondary)
                    }
                }
                touch(stamp)
            case "item_completed":
                guard let item = payload["item"] as? [String: Any], let kind = Self.kind(for: item) else { return }
                recordProgress(kind, at: stamp, itemID: item["id"] as? String)
            default: break
            }
        } else if type == "response_item" {
            // Only a tool's exact name and matching call ID are read; never inspect prompt text, approval reasons, or tool output.
            let itemType = payload["type"] as? String
            if itemType == "function_call", let name = payload["name"] as? String,
               let waiting = Self.blockingRequest(name) {
                guard let callID = payload["call_id"] as? String,
                      !callID.isEmpty, callID.utf8.count <= 160, pendingRequests.count < 32,
                      stamp >= lifecycleAt, now.map({ stamp <= $0 }) ?? true,
                      state != .completed, state != .stopped, resolvedRequests[callID] == nil else { return }
                pendingRequests[callID] = PendingRequest(phase: waiting, timestamp: stamp)
                state = .running
                let meta = Self.classifyToolCall(name, namespace: payload["namespace"] as? String)
                activity(.tool, at: stamp, module: meta.module, detail: meta.detail)
            } else if itemType == "function_call_output",
                      let callID = payload["call_id"] as? String, !callID.isEmpty, callID.utf8.count <= 160,
                      stamp >= lifecycleAt, pendingRequests[callID].map({ stamp >= $0.timestamp }) ?? true {
                pendingRequests.removeValue(forKey: callID); resolvedRequests[callID] = stamp; touch(stamp)
                if resolvedRequests.count > 256, let oldest = resolvedRequests.min(by: { $0.value < $1.value })?.key {
                    resolvedRequests.removeValue(forKey: oldest)
                }
            } else if (itemType == "function_call" || itemType == "custom_tool_call"),
                      let name = payload["name"] as? String, !name.isEmpty {
                let meta = Self.classifyToolCall(name, namespace: payload["namespace"] as? String)
                activity(meta.kind, at: stamp, module: meta.module, detail: meta.detail)
                if stamp > lifecycleAt, state != .completed, state != .stopped { state = .running }
            } else if let kind = Self.kind(for: payload) {
                recordProgress(kind, at: stamp, itemID: payload["id"] as? String)
            }
        }
    }

    public func snapshot(title: String? = nil) -> CodexSessionSnapshot {
        let name = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = project.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "Codex 会话"
        let waiting = pendingRequests.values.contains { $0.phase == .waitingForApproval } ? CodexTaskPhase.waitingForApproval
            : pendingRequests.isEmpty ? nil : CodexTaskPhase.waitingForInput
        return CodexSessionSnapshot(id: id, title: String((name?.isEmpty == false ? name! : fallback).prefix(160)),
            project: project, model: model, startedAt: lastStartAt ?? startedAt, lastActivityAt: lastActivity, tokens: tokens, quota: quota, activities: activities,
            phase: state == .running ? waiting ?? state : state)
    }

    private static func blockingRequest(_ name: String) -> CodexTaskPhase? {
        switch name {
        case "request_permissions", "functions.request_permissions": return .waitingForApproval
        case "request_user_input", "functions.request_user_input": return .waitingForInput
        default: return nil
        }
    }

    private mutating func touch(_ date: Date) {
        if startedAt == nil || date < startedAt! { startedAt = date }
        if lastActivity == nil || date > lastActivity! { lastActivity = date }
    }
    private mutating func recordProgress(_ kind: CodexActivity.Kind, at date: Date, itemID: String? = nil) {
        if kind == .thinking, let itemID, !itemID.isEmpty, itemID.utf8.count <= 160 {
            // Codex emits the same reasoning item in both item_completed and response_item.
            guard !recentReasoningIDs.contains(itemID) else { return }
            recentReasoningIDs.append(itemID)
            if recentReasoningIDs.count > 32 { recentReasoningIDs.removeFirst() }
        }
        let meta = Self.defaultMeta(for: kind)
        activity(kind, at: date, module: meta.module, detail: meta.detail)
        if date > lifecycleAt, state != .completed, state != .stopped { state = .running }
    }
    private mutating func activity(_ kind: CodexActivity.Kind, at date: Date, module: String? = nil, detail: String? = nil) {
        touch(date)
        let item = CodexActivity(timestamp: date, kind: kind, module: module, detail: detail)
        if !activities.contains(item) { activities.append(item) }
        activities.sort { $0.timestamp < $1.timestamp }
        if activities.count > 8 { activities.removeFirst(activities.count - 8) }
    }
    private static func classifyToolCall(_ rawName: String, namespace: String?) -> (kind: CodexActivity.Kind, module: String?, detail: String?) {
        let name = String(rawName.prefix(80))
        let lower = name.lowercased()
        if lower == "request_permissions" || lower == "functions.request_permissions" {
            return (.tool, "Codex · 权限审批", "等待你确认授权请求")
        }
        if lower == "request_user_input" || lower == "functions.request_user_input" {
            return (.tool, "Codex · 交互确认", "等待你补充回复")
        }
        if let kind = specializedToolKind(lower, namespace: namespace) {
            let meta = defaultMeta(for: kind)
            return (kind, meta.module, meta.detail)
        }
        if lower.hasPrefix("mcp__") {
            let parts = name.dropFirst(5).split(separator: "_", maxSplits: 1, omittingEmptySubsequences: true)
            let server = parts.first.map(String.init) ?? "MCP"
            let tool = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: CharacterSet(charactersIn: "_")) : name
            return (.tool, "MCP · \(server)", "正在调用 \(tool)")
        }
        if lower.contains("exec") || lower.contains("shell") || lower.contains("command") || lower.contains("terminal") {
            return (.command, "Codex · 终端命令", "正在执行命令 (\(name))")
        }
        if lower.contains("patch") || lower.contains("edit") || lower.contains("write") {
            return (.fileChange, "Codex · 代码修改", "正在修改文件 (\(name))")
        }
        if lower.contains("read") || lower.contains("search") || lower.contains("grep") || lower.contains("find") {
            return (.fileLookup, "Codex · 代码检索", "正在查阅代码 (\(name))")
        }
        return (.tool, "Codex · 工具模块", "正在调用 \(name)")
    }
    private static func defaultMeta(for kind: CodexActivity.Kind) -> (module: String?, detail: String?) {
        switch kind {
        case .command: return ("Codex · 终端", "正在执行终端命令")
        case .fileChange: return ("Codex · 文件", "正在修改工作区文件")
        case .tool: return ("Codex · 工具", "正在调用工具模块")
        case .message: return ("Codex · 回复", "正在生成回复")
        case .thinking: return ("Codex · 推理", "正在分析与规划步骤")
        case .compaction: return ("Codex · 上下文", "正在压缩上下文")
        case .planning: return ("Codex · 任务计划", "正在更新任务计划")
        case .fileLookup: return ("Codex · 文件查阅", "正在读取或检索工作区文件")
        case .webSearch: return ("Codex · 联网检索", "正在搜索或查阅网页")
        case .viewingImage: return ("Codex · 图片", "正在查看图片")
        case .collaboration: return ("Codex · 子任务协作", "正在协调子任务")
        case .waitingForTool: return ("Codex · 等待工具", "正在等待工具返回")
        case .reviewing: return ("Codex · 自动审批", "正在自动审核授权请求")
        case .toolFailed: return ("Codex · 工具失败", "工具执行失败")
        case .started, .completed, .stopped: return (nil, nil)
        }
    }
    private static func specializedToolKind(_ name: String, namespace: String? = nil) -> CodexActivity.Kind? {
        if name == "sleep", namespace == "clock" { return .waitingForTool }
        if namespace == "collaboration" { return .collaboration }
        switch name {
        case "update_plan", "functions.update_plan": return .planning
        case "read_file", "view_file", "list_dir", "list_files", "search_code": return .fileLookup
        case "web.search", "web.run", "web_search", "search_web": return .webSearch
        case "view_image", "functions.view_image": return .viewingImage
        case "spawn_agent", "send_input", "wait_agent", "resume_agent", "close_agent",
             "collaboration.spawn_agent", "collaboration.send_message", "collaboration.wait_agent",
             "collaboration.followup_task", "collaboration.interrupt_agent": return .collaboration
        case "wait", "functions.wait", "clock.sleep": return .waitingForTool
        default: return nil
        }
    }
    private static func kind(for item: [String: Any]) -> CodexActivity.Kind? {
        let failed = item["status"] as? String == "failed"
        switch item["type"] as? String {
        case "CommandExecution":
            if failed { return .toolFailed }
            // Use Codex's parsed command categories without reading command text or filenames.
            let commands = item["parsed_cmd"] as? [[String: Any]] ?? []
            let isFileLookup = !commands.isEmpty && commands.allSatisfy {
                ["read", "list_files", "search"].contains($0["type"] as? String ?? "")
            }
            return isFileLookup ? .fileLookup : .command
        case "FileChange": return failed ? .toolFailed : .fileChange
        case "McpToolCall":
            if failed { return .toolFailed }
            return (item["tool"] as? String).flatMap { specializedToolKind($0.lowercased()) } ?? .tool
        case "function_call", "custom_tool_call": return .tool
        case "AgentMessage": return .message
        case "Reasoning", "reasoning": return .thinking
        case "ContextCompaction": return .compaction
        case "Plan", "plan": return .planning
        case "WebSearch", "web_search_call": return .webSearch
        case "ImageView": return .viewingImage
        case "CollabToolCall", "CollabAgentToolCall": return .collaboration
        case "Extension":
            return (item["kind"] as? String).flatMap { specializedToolKind($0) }
        default: return nil
        }
    }
    private static func count(_ value: Any?) -> Int64? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              number.doubleValue.isFinite, number.doubleValue >= 0, number.doubleValue < Double(Int64.max),
              number.doubleValue.rounded(.down) == number.doubleValue else { return nil }
        return number.int64Value
    }
    private static func window(_ value: Any?) -> CodexQuotaWindow? {
        guard let data = value as? [String: Any], let percent = data["used_percent"] as? NSNumber,
              CFGetTypeID(percent) != CFBooleanGetTypeID(), percent.doubleValue.isFinite,
              (0...100).contains(percent.doubleValue), let minutes = count(data["window_minutes"]), minutes > 0, minutes <= 525_600,
              let reset = data["resets_at"] as? NSNumber, reset.doubleValue.isFinite, reset.doubleValue > 0 else { return nil }
        return CodexQuotaWindow(usedPercent: percent.doubleValue, durationMinutes: Int(minutes), resetsAt: Date(timeIntervalSince1970: reset.doubleValue))
    }
}
