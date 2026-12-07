#if os(macOS)
import AppKit
import Foundation
import Observation
import TokenfieldCore

struct GitCommandOutput: Sendable {
    let exitCode: Int32
    let stdout: String
    let stderr: String

    var combinedOutput: String {
        [stdout, stderr]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}

enum GitHubCardPublishError: LocalizedError, Equatable {
    case featureDisabled
    case invalidRepository
    case missingLocalDirectory
    case staleBookmark
    case notAGitRepository
    case fileWriteFailed(String)
    case networkFailure(String)
    case authOrPermissionFailure(String)
    case gitConflict(String)
    case gitCommandFailed(step: String, detail: String)

    var errorDescription: String? {
        switch self {
        case .featureDisabled:
            return "请先开启「GitHub 主页卡片」开关后再发布。"
        case .invalidRepository:
            return "目标仓库格式无效，请输入 owner/repo（例如 owner/repo）。"
        case .missingLocalDirectory:
            return "请先选择一个已克隆到本地的 GitHub 仓库文件夹。"
        case .staleBookmark:
            return "本地仓库目录授权已失效，请重新点击「选择本地仓库…」完成授权。"
        case .notAGitRepository:
            return "所选目录不是 Git 仓库（缺少 .git），请先克隆目标仓库到本地。"
        case .fileWriteFailed(let detail):
            return "写入卡片或账本文件失败：\(detail)"
        case .networkFailure(let detail):
            return "网络连接失败，无法连接 GitHub，请检查网络或代理后重试。\(detail.isEmpty ? "" : "\n详情：\(detail)")"
        case .authOrPermissionFailure(let detail):
            return "Git 认证或仓库权限失败，请确认本机 SSH Key 或 Git 凭据助手已授权该仓库。\(detail.isEmpty ? "" : "\n详情：\(detail)")"
        case .gitConflict(let detail):
            return "Git 同步出现冲突或工作区有未提交改动（不会强制推送），请先在该仓库手动处理后再发布。\(detail.isEmpty ? "" : "\n详情：\(detail)")"
        case .gitCommandFailed(let step, let detail):
            return "执行 \(step) 失败：\(detail.isEmpty ? "未知错误" : detail)"
        }
    }
}

enum GitHubCardPublishResult: Equatable, Sendable {
    case published(summary: GitHubCardSummary, commitCreated: Bool)
    case upToDate(summary: GitHubCardSummary)
}

protocol GitCommandRunning: Sendable {
    func run(arguments: [String], in directory: URL) async throws -> GitCommandOutput
}

struct SystemGitCommandRunner: GitCommandRunning {
    /// Resolves a real Mach-O `git` binary instead of macOS's `/usr/bin/git` xcrun shim,
    /// because `xcrun` explicitly refuses to execute inside an App Sandbox.
    private static func resolveGitExecutable() -> (executable: URL, execPath: String?) {
        let fm = FileManager.default
        let candidates = [
            "/Library/Developer/CommandLineTools/usr/bin/git",
            "/Applications/Xcode.app/Contents/Developer/usr/bin/git",
            "/Applications/Xcode-beta.app/Contents/Developer/usr/bin/git",
            "/opt/homebrew/bin/git",
            "/usr/local/bin/git"
        ]
        for path in candidates where fm.isExecutableFile(atPath: path) {
            let url = URL(fileURLWithPath: path)
            let prefixDir = url.deletingLastPathComponent().deletingLastPathComponent()
            let gitCore = prefixDir.appendingPathComponent("libexec/git-core", isDirectory: true).path
            var isDir: ObjCBool = false
            let execPath = (fm.fileExists(atPath: gitCore, isDirectory: &isDir) && isDir.boolValue) ? gitCore : nil
            return (url, execPath)
        }
        return (URL(fileURLWithPath: "/usr/bin/git"), nil)
    }

    func run(arguments: [String], in directory: URL) async throws -> GitCommandOutput {
        // Hard safety guard: never permit force-push flags.
        precondition(!arguments.contains("--force") && !arguments.contains("-f") && !arguments.contains("--force-with-lease"),
                     "Force push is strictly forbidden in Tokenfield GitHubCard publisher.")

        return try await Task.detached(priority: .userInitiated) {
            let resolved = Self.resolveGitExecutable()
            let process = Process()
            process.executableURL = resolved.executable
            process.arguments = arguments
            process.currentDirectoryURL = directory

            var env = ProcessInfo.processInfo.environment
            env["GIT_TERMINAL_PROMPT"] = "0"
            env["GIT_HTTP_LOW_SPEED_LIMIT"] = "1000"
            env["GIT_HTTP_LOW_SPEED_TIME"] = "25"
            if env["GIT_SSH_COMMAND"] == nil {
                env["GIT_SSH_COMMAND"] = "ssh -o BatchMode=yes -o ConnectTimeout=15"
            }
            env["LC_ALL"] = "C"
            let gitBinDir = resolved.executable.deletingLastPathComponent().path
            let basePath = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
            env["PATH"] = "\(gitBinDir):/opt/homebrew/bin:/usr/local/bin:\(basePath)"
            if let execPath = resolved.execPath {
                env["GIT_EXEC_PATH"] = execPath
            }
            if let realHome = CodexMonitorStore.userHomeDirectory()?.path {
                env["HOME"] = realHome
            }
            process.environment = env

            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe

            let outGroup = DispatchGroup()
            var outData = Data()
            var errData = Data()

            try process.run()

            outGroup.enter()
            DispatchQueue.global(qos: .utility).async {
                outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                outGroup.leave()
            }
            outGroup.enter()
            DispatchQueue.global(qos: .utility).async {
                errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                outGroup.leave()
            }

            process.waitUntilExit()
            outGroup.wait()

            let stdout = String(data: outData, encoding: .utf8) ?? ""
            let stderr = String(data: errData, encoding: .utf8) ?? ""
            return GitCommandOutput(exitCode: process.terminationStatus, stdout: stdout, stderr: stderr)
        }.value
    }
}

@MainActor
@Observable
final class GitHubCardPublisherStore {
    private static let configKey = "github-card.config.v1"
    private static let bookmarkKey = "github-card.repo-bookmark.v1"
    private static let pathKey = "github-card.repo-path.v1"

    var config: GitHubCardConfig {
        didSet { persistConfig() }
    }

    private(set) var localRepoDisplayPath: String?
    private(set) var isPublishing = false
    private(set) var isTestingConnection = false
    private(set) var lastStatusMessage: String?
    private(set) var lastStatusIsError = false
    private(set) var lastPublishedSummary: GitHubCardSummary?
    private(set) var cachedDeviceLedger: [GitHubCardDailyRecord] = []
    private(set) var cachedOtherLedgers: [[GitHubCardDailyRecord]] = []

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let gitRunner: any GitCommandRunning
    @ObservationIgnored private var lastAutoAttemptAt: Date?

    init(
        defaults: UserDefaults = .standard,
        gitRunner: any GitCommandRunning = SystemGitCommandRunner()
    ) {
        self.defaults = defaults
        self.gitRunner = gitRunner
        if let data = defaults.data(forKey: Self.configKey),
           let decoded = try? JSONDecoder().decode(GitHubCardConfig.self, from: data) {
            self.config = decoded
        } else {
            self.config = GitHubCardConfig()
        }
        self.localRepoDisplayPath = defaults.string(forKey: Self.pathKey)
    }

    var hasLocalRepository: Bool {
        defaults.data(forKey: Self.bookmarkKey) != nil || (localRepoDisplayPath?.isEmpty == false)
    }

    func chooseRepositoryFolder() {
        let panel = NSOpenPanel()
        panel.title = "选择本地 GitHub 仓库文件夹"
        panel.message = "请选择已克隆到本地的 GitHub 主页仓库文件夹（例如 \(config.sanitizedRepository ?? GitHubCardConfig.defaultRepository)）。Tokenfield 仅写入 tokenfield/ 下的 SVG 与聚合数字账本，不接触任何凭据。"
        panel.prompt = "选择此仓库"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = false
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                self?.setRepositoryFolder(url)
            }
        }
    }

    func setRepositoryFolder(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let bookmark = try url.bookmarkData(
                options: [.withSecurityScope],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            defaults.set(bookmark, forKey: Self.bookmarkKey)
            defaults.set(url.path, forKey: Self.pathKey)
            if localRepoDisplayPath != url.path {
                localRepoDisplayPath = url.path
            }
            lastStatusIsError = false

            let gitMarker = url.appendingPathComponent(".git")
            if FileManager.default.fileExists(atPath: gitMarker.path) {
                lastStatusMessage = "已绑定本地仓库：\(url.lastPathComponent)"
                let loaded = Self.loadExistingLedgers(in: url, currentDeviceFilename: config.sanitizedDeviceFilename)
                cachedDeviceLedger = loaded.current
                cachedOtherLedgers = loaded.others
            } else {
                cachedDeviceLedger = []
                cachedOtherLedgers = []
                lastStatusIsError = true
                lastStatusMessage = GitHubCardPublishError.notAGitRepository.localizedDescription
            }
        } catch {
            lastStatusIsError = true
            lastStatusMessage = "无法保存仓库文件夹授权：\(error.localizedDescription)"
        }
    }

    func clearRepositoryFolder() {
        defaults.removeObject(forKey: Self.bookmarkKey)
        defaults.removeObject(forKey: Self.pathKey)
        localRepoDisplayPath = nil
        cachedDeviceLedger = []
        cachedOtherLedgers = []
        lastStatusMessage = nil
        lastStatusIsError = false
    }

    func reportSelectionError(_ detail: String) {
        lastStatusIsError = true
        lastStatusMessage = "无法选择本地仓库文件夹：\(detail)"
    }

    func reportShareStatus(_ message: String, isError: Bool = false) {
        lastStatusIsError = isError
        lastStatusMessage = message
    }

    /// Read-only diagnostic check: validates `.git`, `origin` remote, and authentication via `git ls-remote --heads origin`.
    /// Never modifies repository files or touches credentials.
    func testGitConnection() async {
        guard !isPublishing && !isTestingConnection else { return }
        let isEN = AppLocalization.isEnglish()
        let repoURL: URL
        do {
            repoURL = try resolveBookmarkedRepository()
        } catch let err as GitHubCardPublishError {
            _ = fail(err)
            return
        } catch {
            _ = fail(.staleBookmark)
            return
        }

        isTestingConnection = true
        lastStatusIsError = false
        lastStatusMessage = isEN ? "Testing Git remote & authentication…" : "正在检测本机 Git 认证与远程仓库连通性…"
        defer { isTestingConnection = false }

        let scoped = repoURL.startAccessingSecurityScopedResource()
        defer { if scoped { repoURL.stopAccessingSecurityScopedResource() } }

        let gitMarker = repoURL.appendingPathComponent(".git")
        guard FileManager.default.fileExists(atPath: gitMarker.path) else {
            _ = fail(.notAGitRepository)
            return
        }

        do {
            let remoteOut = try await gitRunner.run(arguments: ["remote", "get-url", "origin"], in: repoURL)
            if remoteOut.exitCode != 0 {
                lastStatusIsError = true
                lastStatusMessage = isEN
                    ? "No 'origin' remote found in this repository. Please clone from GitHub first."
                    : "该仓库尚未配置 origin 远程地址，请先从 GitHub 克隆目标仓库。"
                return
            }
            let remoteURL = remoteOut.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            let protoLabel = remoteURL.hasPrefix("git@") || remoteURL.hasPrefix("ssh://") ? "SSH" : "HTTPS"

            let probeOut = try await gitRunner.run(arguments: ["ls-remote", "--heads", "origin"], in: repoURL)
            if probeOut.exitCode != 0 {
                _ = fail(classifyGitError(step: "git ls-remote", output: probeOut))
                return
            }

            lastStatusIsError = false
            lastStatusMessage = isEN
                ? "Git connection verified (\(protoLabel)): \(remoteURL). Ready to publish."
                : "Git 连接与认证畅通（\(protoLabel)）：\(remoteURL)，可直接一键发布。"
        } catch {
            _ = fail(.gitCommandFailed(step: "git ls-remote", detail: error.localizedDescription))
        }
    }

    /// Loads existing JSONL ledgers asynchronously off the main thread so SwiftUI body stays 100% pure.
    func refreshCachedLedgers() async {
        guard let bookmarkData = defaults.data(forKey: Self.bookmarkKey) else {
            cachedDeviceLedger = []
            cachedOtherLedgers = []
            return
        }
        let deviceStem = config.sanitizedDeviceFilename
        let loaded = await Task.detached(priority: .utility) { () -> (path: String?, current: [GitHubCardDailyRecord], others: [[GitHubCardDailyRecord]]) in
            var stale = false
            guard let url = try? URL(
                resolvingBookmarkData: bookmarkData,
                options: [.withSecurityScope, .withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            ) else {
                return (nil, [], [])
            }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let ledgers = Self.loadExistingLedgers(in: url, currentDeviceFilename: deviceStem)
            return (url.path, ledgers.current, ledgers.others)
        }.value

        if let path = loaded.path, localRepoDisplayPath != path {
            localRepoDisplayPath = path
        }
        if cachedDeviceLedger != loaded.current {
            cachedDeviceLedger = loaded.current
        }
        if cachedOtherLedgers != loaded.others {
            cachedOtherLedgers = loaded.others
        }
    }

    /// Pure in-memory preview summary — zero disk I/O, zero state mutations.
    func previewSummary(
        input: GitHubCardAggregationInput,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> GitHubCardSummary {
        let fresh = GitHubCardAggregator.aggregate(input: input, now: now, calendar: calendar)
        let mergedDevice = GitHubCardLedger.upsert(existing: cachedDeviceLedger, updates: fresh)
        let combined = cachedOtherLedgers.isEmpty
            ? mergedDevice
            : GitHubCardLedger.mergeAcrossDevices([mergedDevice] + cachedOtherLedgers)
        return GitHubCardAggregator.summarize(
            records: combined,
            settings: input.settings,
            options: config.renderOptions,
            now: now,
            calendar: calendar
        )
    }

    /// Renders pure in-memory preview SVGs matching the user's current customization options.
    func previewSVGs(summary: GitHubCardSummary, theme: GitHubCardTheme) -> (stats: String, daily: String) {
        let opts = config.renderOptions
        return (
            stats: GitHubCardSVGRenderer.renderStatsCard(summary: summary, theme: theme, options: opts),
            daily: GitHubCardSVGRenderer.renderDailyCard(summary: summary, theme: theme, options: opts)
        )
    }

    /// Invoked from the existing in-app periodic timer loop; respects user-configured interval without creating launchd daemons.
    func evaluateDailyAutoPublishIfNeeded(
        inputProvider: () -> GitHubCardAggregationInput,
        now: Date = Date(),
        calendar: Calendar = .current
    ) async {
        guard config.enabled,
              config.autoPublishDaily,
              !isPublishing,
              hasLocalRepository,
              config.sanitizedRepository != nil else {
            return
        }
        let interval = config.autoPublishIntervalSeconds
        if let lastPublished = config.lastPublishedAt, now.timeIntervalSince(lastPublished) < interval {
            return
        }
        let retryCooldown = min(interval, 600)
        if let lastAttempt = lastAutoAttemptAt, now.timeIntervalSince(lastAttempt) < retryCooldown {
            return
        }
        lastAutoAttemptAt = now
        _ = await publishNow(input: inputProvider(), now: now, calendar: calendar)
    }

    @discardableResult
    func publishNow(
        input: GitHubCardAggregationInput,
        now: Date = Date(),
        calendar: Calendar = .current
    ) async -> Result<GitHubCardPublishResult, GitHubCardPublishError> {
        guard !isPublishing else {
            return .failure(.gitCommandFailed(step: "发布", detail: "正在发布中，请稍候。"))
        }
        guard config.enabled else {
            return fail(.featureDisabled)
        }
        guard config.sanitizedRepository != nil else {
            return fail(.invalidRepository)
        }

        let repoURL: URL
        do {
            repoURL = try resolveBookmarkedRepository()
        } catch let err as GitHubCardPublishError {
            return fail(err)
        } catch {
            return fail(.staleBookmark)
        }

        isPublishing = true
        lastStatusIsError = false
        lastStatusMessage = "正在生成卡片并同步至 GitHub…"
        defer { isPublishing = false }

        let scoped = repoURL.startAccessingSecurityScopedResource()
        defer { if scoped { repoURL.stopAccessingSecurityScopedResource() } }

        let fm = FileManager.default
        let gitMarker = repoURL.appendingPathComponent(".git")
        guard fm.fileExists(atPath: gitMarker.path) else {
            return fail(.notAGitRepository)
        }

        // 1. Read existing JSONL ledgers and build updated cards + idempotent device ledger
        let deviceStem = config.sanitizedDeviceFilename
        let existing = Self.loadExistingLedgers(in: repoURL, currentDeviceFilename: deviceStem)
        let bundle = GitHubCardAggregator.buildBundle(
            existingDeviceRecords: existing.current,
            otherDeviceLedgers: existing.others,
            input: input,
            options: config.renderOptions,
            now: now,
            calendar: calendar
        )
        cachedDeviceLedger = GitHubCardLedger.parseJSONL(bundle.deviceJSONL)
        cachedOtherLedgers = existing.others

        // 2. Write 4 SVGs + device JSONL atomically under tokenfield/
        let tokenfieldDir = repoURL.appendingPathComponent("tokenfield", isDirectory: true)
        let dataDir = tokenfieldDir.appendingPathComponent("data", isDirectory: true)
        let ledgerFileName = "\(deviceStem).jsonl"
        let filesToWrite: [(URL, String)] = [
            (tokenfieldDir.appendingPathComponent("stats.svg"), bundle.statsLightSVG),
            (tokenfieldDir.appendingPathComponent("stats-dark.svg"), bundle.statsDarkSVG),
            (tokenfieldDir.appendingPathComponent("daily.svg"), bundle.dailyLightSVG),
            (tokenfieldDir.appendingPathComponent("daily-dark.svg"), bundle.dailyDarkSVG),
            (dataDir.appendingPathComponent(ledgerFileName), bundle.deviceJSONL)
        ]

        do {
            try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
            for (fileURL, content) in filesToWrite {
                try content.write(to: fileURL, atomically: true, encoding: .utf8)
            }
        } catch {
            return fail(.fileWriteFailed(error.localizedDescription))
        }

        // 3. git add
        let relativeFiles = [
            "tokenfield/stats.svg",
            "tokenfield/stats-dark.svg",
            "tokenfield/daily.svg",
            "tokenfield/daily-dark.svg",
            "tokenfield/data/\(ledgerFileName)"
        ]
        do {
            let addOut = try await gitRunner.run(arguments: ["add", "--"] + relativeFiles, in: repoURL)
            if addOut.exitCode != 0 {
                return fail(classifyGitError(step: "git add", output: addOut))
            }

            // 4. Check if staged changes exist
            let diffOut = try await gitRunner.run(arguments: ["diff", "--cached", "--quiet", "--", "tokenfield/"], in: repoURL)
            var commitCreated = false
            if diffOut.exitCode == 1 {
                let commitOut = try await gitRunner.run(
                    arguments: ["commit", "-m", "chore: update tokenfield cards"],
                    in: repoURL
                )
                if commitOut.exitCode != 0 {
                    return fail(classifyGitError(step: "git commit", output: commitOut))
                }
                commitCreated = true
            } else if diffOut.exitCode != 0 {
                return fail(classifyGitError(step: "git diff", output: diffOut))
            } else {
                // No new staged diff; check whether branch has unpushed commits
                let statusOut = try await gitRunner.run(arguments: ["status", "--porcelain", "--branch"], in: repoURL)
                let hasAhead = statusOut.stdout.contains("[ahead ")
                if !hasAhead {
                    let today = DateCodec.day(now, calendar: calendar)
                    config.lastPublishedDay = today
                    config.lastPublishedAt = now
                    lastPublishedSummary = bundle.summary
                    lastStatusIsError = false
                    lastStatusMessage = "数据未变化，卡片已是最新（\(today)）。"
                    return .success(.upToDate(summary: bundle.summary))
                }
            }

            // 5. git pull --rebase --autostash (no force!)
            let pullOut = try await gitRunner.run(arguments: ["pull", "--rebase", "--autostash"], in: repoURL)
            if pullOut.exitCode != 0 {
                await abortRebaseIfInProgress(in: repoURL)
                return fail(classifyGitError(step: "git pull --rebase", output: pullOut))
            }

            // 6. git push (no force!)
            let pushOut = try await gitRunner.run(arguments: ["push"], in: repoURL)
            if pushOut.exitCode != 0 {
                return fail(classifyGitError(step: "git push", output: pushOut))
            }

            let today = DateCodec.day(now, calendar: calendar)
            config.lastPublishedDay = today
            config.lastPublishedAt = now
            lastPublishedSummary = bundle.summary
            lastStatusIsError = false
            let timeStr = now.formatted(date: .omitted, time: .shortened)
            lastStatusMessage = "已成功发布至 \(config.sanitizedRepository ?? config.repository)（\(today) \(timeStr)）。"
            return .success(.published(summary: bundle.summary, commitCreated: commitCreated))
        } catch {
            return fail(.gitCommandFailed(step: "git", detail: error.localizedDescription))
        }
    }

    // MARK: - Private Helpers

    private func persistConfig() {
        if let data = try? JSONEncoder().encode(config) {
            defaults.set(data, forKey: Self.configKey)
        }
    }

    private func fail(_ error: GitHubCardPublishError) -> Result<GitHubCardPublishResult, GitHubCardPublishError> {
        lastStatusIsError = true
        lastStatusMessage = error.localizedDescription
        return .failure(error)
    }

    private func resolveBookmarkedRepository() throws -> URL {
        guard let data = defaults.data(forKey: Self.bookmarkKey) else {
            if let fallback = localRepoDisplayPath, !fallback.isEmpty {
                return URL(fileURLWithPath: fallback, isDirectory: true)
            }
            throw GitHubCardPublishError.missingLocalDirectory
        }
        var stale = false
        let url = try URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope, .withoutUI],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        )
        if stale {
            if let refreshed = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) {
                defaults.set(refreshed, forKey: Self.bookmarkKey)
            }
        }
        if localRepoDisplayPath != url.path {
            localRepoDisplayPath = url.path
        }
        return url
    }

    nonisolated private static func loadExistingLedgers(
        in repoURL: URL,
        currentDeviceFilename: String
    ) -> (current: [GitHubCardDailyRecord], others: [[GitHubCardDailyRecord]]) {
        let dataDir = repoURL
            .appendingPathComponent("tokenfield", isDirectory: true)
            .appendingPathComponent("data", isDirectory: true)
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: dataDir,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return ([], [])
        }
        let targetFile = "\(currentDeviceFilename).jsonl"
        var current: [GitHubCardDailyRecord] = []
        var others: [[GitHubCardDailyRecord]] = []

        for file in children where file.pathExtension == "jsonl" {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            let parsed = GitHubCardLedger.parseJSONL(text)
            if file.lastPathComponent == targetFile {
                current = parsed
            } else if !parsed.isEmpty {
                others.append(parsed)
            }
        }
        return (current, others)
    }

    private func abortRebaseIfInProgress(in repoURL: URL) async {
        let fm = FileManager.default
        let gitDir = repoURL.appendingPathComponent(".git", isDirectory: true)
        let rebaseMerge = gitDir.appendingPathComponent("rebase-merge")
        let rebaseApply = gitDir.appendingPathComponent("rebase-apply")
        if fm.fileExists(atPath: rebaseMerge.path) || fm.fileExists(atPath: rebaseApply.path) {
            _ = try? await gitRunner.run(arguments: ["rebase", "--abort"], in: repoURL)
        }
    }

    private func classifyGitError(step: String, output: GitCommandOutput) -> GitHubCardPublishError {
        let raw = output.combinedOutput
        let snippet = String(raw.prefix(240))
        let lower = raw.lowercased()

        if lower.contains("conflict")
            || lower.contains("could not apply")
            || lower.contains("cannot pull with rebase")
            || lower.contains("unstaged changes")
            || lower.contains("non-fast-forward")
            || lower.contains("failed to push some refs")
            || lower.contains("merge conflict") {
            return .gitConflict(snippet)
        }
        if lower.contains("permission denied")
            || lower.contains("publickey")
            || lower.contains("authentication failed")
            || lower.contains("could not read username")
            || lower.contains("operation not permitted")
            || lower.contains("repository not found")
            || lower.contains("403")
            || lower.contains("access denied")
            || lower.contains("host key verification failed") {
            return .authOrPermissionFailure(snippet)
        }
        if lower.contains("could not resolve host")
            || lower.contains("failed to connect")
            || lower.contains("connection timed out")
            || lower.contains("operation timed out")
            || lower.contains("network is unreachable")
            || lower.contains("connection reset")
            || lower.contains("could not read from remote")
            || lower.contains("unable to access") {
            return .networkFailure(snippet)
        }
        return .gitCommandFailed(step: step, detail: snippet)
    }
}
#endif
