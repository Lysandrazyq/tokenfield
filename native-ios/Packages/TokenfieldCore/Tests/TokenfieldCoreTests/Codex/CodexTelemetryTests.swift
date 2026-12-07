import XCTest
@testable import TokenfieldCore

final class CodexTelemetryTests: XCTestCase {
    func testReplayedTurnStartCannotForgetResolvedWaitOrReopenKnownCompletedTurn() {
        for start in [#"{"type":"task_started"}"#, #"{"type":"task_started","turn_id":"one"}"#] {
            var log = CodexTelemetryAccumulator(fileID: "fixture")
            let call = event("response_item", #"{"type":"function_call","name":"request_user_input","call_id":"q"}"#, seconds: 1)
            log.consume(line: event("event_msg", start))
            log.consume(line: call)
            log.consume(line: event("response_item", #"{"type":"function_call_output","call_id":"q"}"#, seconds: 2))
            log.consume(line: event("event_msg", start))
            log.consume(line: call)
            XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(3)), .running)
        }
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("event_msg", #"{"type":"task_complete","turn_id":"one"}"#, seconds: 3))
        log.consume(line: event("event_msg", #"{"type":"task_started","turn_id":"one"}"#, seconds: 4))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(4)), .completed)
        log.consume(line: event("event_msg", #"{"type":"task_started","turn_id":"two"}"#, seconds: 5))
        log.consume(line: event("response_item", #"{"type":"function_call","name":"request_user_input","call_id":"new"}"#, seconds: 6))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(7)), .waitingForInput)
    }
    func testResolvedRequestReplayAndOutputBeforeCallNeverRecreateAWait() {
        for outputFirst in [false, true] {
            var log = CodexTelemetryAccumulator(fileID: "fixture")
            log.consume(line: event("event_msg", #"{"type":"task_started"}"#))
            let call = event("response_item", #"{"type":"function_call","name":"request_user_input","call_id":"q"}"#, seconds: 1)
            let output = event("response_item", #"{"type":"function_call_output","call_id":"q"}"#, seconds: 2)
            if !outputFirst { log.consume(line: call) }
            log.consume(line: output); log.consume(line: call)
            XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(3)), .running)
        }
    }
    func testTerminalTurnCannotBeReopenedByLateReasoningAndFutureLifecycleIsIgnored() {
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("event_msg", #"{"type":"task_started"}"#), observedAt: now)
        log.consume(line: event("event_msg", #"{"type":"task_complete"}"#, seconds: 1), observedAt: now.addingTimeInterval(1))
        log.consume(line: event("response_item", #"{"type":"reasoning"}"#, seconds: 2), observedAt: now.addingTimeInterval(2))
        log.consume(line: event("response_item", #"{"type":"function_call","name":"request_permissions","call_id":"late"}"#, seconds: 3), observedAt: now.addingTimeInterval(3))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(4)), .completed)
        log.consume(line: event("event_msg", #"{"type":"task_started"}"#, seconds: 1_000), observedAt: now.addingTimeInterval(4))
        log.consume(line: event("event_msg", #"{"type":"task_started"}"#, seconds: 5), observedAt: now.addingTimeInterval(5))
        log.consume(line: event("response_item", #"{"type":"function_call","name":"request_user_input","call_id":"new"}"#, seconds: 6), observedAt: now.addingTimeInterval(6))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(7)), .waitingForInput)
    }
    func testLateCompletedToolItemCannotReopenTerminalTurn() {
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("event_msg", #"{"type":"task_complete"}"#))
        log.consume(line: event("event_msg", #"{"type":"item_completed","item":{"type":"McpToolCall"}}"#, seconds: 1))
        log.consume(line: event("response_item", #"{"type":"function_call","name":"request_user_input","call_id":"late"}"#, seconds: 2))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(3)), .completed)
    }
    func testRestartedReaderWithTerminalSuffixDoesNotInventApproval() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appendingPathComponent("sessions/2033/05/18")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let rows = [event("session_meta", #"{"id":"fixture"}"#), event("event_msg", #"{"type":"task_complete"}"#),
                    event("response_item", #"{"type":"reasoning"}"#, seconds: 1),
                    event("response_item", #"{"type":"function_call","name":"request_permissions","call_id":"late"}"#, seconds: 2)]
        var data = Data(); for row in rows { data.append(row); data.append(10) }
        try data.write(to: folder.appendingPathComponent("rollout-fixture.jsonl"))
        let snapshot = try await CodexLogReader(rootURL: root).refresh(now: now.addingTimeInterval(3))
        XCTAssertEqual(snapshot.sessions.first?.phase(at: now.addingTimeInterval(3)), .completed)
    }
    private let now = Date(timeIntervalSince1970: 2_000_000_000)

    private func event(_ type: String, _ payload: String, seconds: Int = 0) -> Data {
        let time = ISO8601DateFormatter().string(from: now.addingTimeInterval(Double(seconds)))
        return Data("{\"timestamp\":\"\(time)\",\"type\":\"\(type)\",\"payload\":\(payload)}".utf8)
    }

    func testDistinctProgressUsesStructuredToolAndEventMetadata() throws {
        let entries: [(String, String, CodexActivity.Kind, String)] = [
            ("response_item", #"{"type":"function_call","name":"functions.update_plan","arguments":"SECRET"}"#, .planning, "制定计划"),
            ("event_msg", #"{"type":"item_completed","item":{"type":"CommandExecution","status":"completed","parsed_cmd":[{"type":"read","path":"SECRET"}]}}"#, .fileLookup, "查阅文件"),
            ("event_msg", #"{"type":"item_completed","item":{"type":"Extension","kind":"web.search","query":"SECRET"}}"#, .webSearch, "联网检索"),
            ("event_msg", #"{"type":"item_completed","item":{"type":"ImageView","path":"SECRET"}}"#, .viewingImage, "查看图片"),
            ("response_item", #"{"type":"function_call","name":"collaboration.spawn_agent","arguments":"SECRET"}"#, .collaboration, "子任务协作"),
            ("response_item", #"{"type":"custom_tool_call","name":"sleep","namespace":"clock","input":"SECRET"}"#, .waitingForTool, "等待工具"),
            ("event_msg", #"{"type":"item_completed","item":{"type":"CommandExecution","status":"failed","aggregated_output":"SECRET"}}"#, .toolFailed, "工具失败")
        ]
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("event_msg", #"{"type":"task_started"}"#))
        for (index, entry) in entries.enumerated() {
            log.consume(line: event(entry.0, entry.1, seconds: index + 1))
            let snapshot = log.snapshot()
            XCTAssertEqual(snapshot.activities.last?.kind, entry.2)
            XCTAssertEqual(snapshot.activities.last?.kind.capsuleLabel, entry.3)
            XCTAssertEqual(snapshot.phase(at: now.addingTimeInterval(Double(index + 1))), .running)
            XCTAssertFalse(String(decoding: try JSONEncoder().encode(snapshot), as: UTF8.self).contains("SECRET"))
        }
    }

    func testSameReasoningItemFromBothStreamsOnlyAppearsOnce() {
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("event_msg", #"{"type":"task_started"}"#))
        log.consume(line: event("event_msg", #"{"type":"item_completed","item":{"type":"Reasoning","id":"reason-1"}}"#, seconds: 1))
        log.consume(line: event("response_item", #"{"type":"reasoning","id":"reason-1"}"#, seconds: 2))
        log.consume(line: event("response_item", #"{"type":"reasoning","id":"reason-2"}"#, seconds: 3))
        XCTAssertEqual(log.snapshot().activities.filter { $0.kind == .thinking }.map(\.timestamp), [
            now.addingTimeInterval(1), now.addingTimeInterval(3)
        ])
    }

    func testRealQuotaWindowIsIndependentOfTokensAndExpiresToUnknown() {
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("event_msg", #"{"type":"token_count","info":{"total_token_usage":{"input_tokens":1200,"cached_input_tokens":1000,"output_tokens":80,"reasoning_output_tokens":20,"total_tokens":1280}},"rate_limits":{"limit_id":"codex","primary":{"used_percent":90,"window_minutes":300,"resets_at":2000000060},"secondary":{"used_percent":14,"window_minutes":10080,"resets_at":2000003600},"plan_type":"plus"}}"#))
        let snapshot = log.snapshot()
        XCTAssertEqual(snapshot.tokens?.total, 1280)
        XCTAssertEqual(snapshot.tokens?.cachedInput, 1000)
        XCTAssertEqual(snapshot.quota?.primary?.remainingPercent(at: now), 10)
        XCTAssertEqual(snapshot.quota?.secondary?.remainingPercent(at: now), 86)
        XCTAssertNil(snapshot.quota?.primary?.remainingPercent(at: now.addingTimeInterval(60)))
        XCTAssertEqual(snapshot.quota?.reportedAt, now)
    }

    func testUnknownInvalidAndNullDataNeverBecomeZeroQuota() {
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("event_msg", #"{"type":"token_count","info":null,"rate_limits":null}"#))
        XCTAssertNil(log.snapshot().tokens)
        XCTAssertNil(log.snapshot().quota)
        log.consume(line: event("event_msg", #"{"type":"token_count","info":{"total_token_usage":{"input_tokens":-1}},"rate_limits":{"primary":{"used_percent":101,"window_minutes":300,"resets_at":2000000060}}}"#))
        XCTAssertNil(log.snapshot().quota)
        XCTAssertNil(log.snapshot().tokens?.input)
    }

    func testOldTurnCompletionCannotFinishNewTurnAndQuietIsNotCompletion() {
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("event_msg", #"{"type":"task_started","turn_id":"first"}"#))
        log.consume(line: event("event_msg", #"{"type":"task_started","turn_id":"second"}"#, seconds: 5))
        log.consume(line: event("event_msg", #"{"type":"task_complete","turn_id":"first"}"#, seconds: 6))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(10)), .running)
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(200)), .quiet)
        log.consume(line: event("event_msg", #"{"type":"task_complete","turn_id":"second"}"#, seconds: 210))
        log.consume(line: event("event_msg", #"{"type":"token_count","info":null,"rate_limits":null}"#, seconds: 211))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(212)), .completed)
    }

    func testMalformedAndFutureEventsDoNotPreventLaterActivity() {
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: Data("{broken".utf8))
        log.consume(line: event("future_record", #"{"new_field":"ignored"}"#))
        log.consume(line: event("event_msg", #"{"type":"task_started","turn_id":"live"}"#, seconds: 1))
        log.consume(line: event("event_msg", #"{"type":"turn_aborted","turn_id":"live"}"#, seconds: 2))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(3)), .stopped)
        XCTAssertEqual(log.malformedLineCount, 1)
    }

    func testMetadataAndActivityNeverRetainPromptReasoningOrCommandOutput() throws {
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("session_meta", #"{"id":"safe-id","cwd":"/tmp/project","originator":"Codex Desktop","base_instructions":"PRIVATE_PROMPT"}"#))
        log.consume(line: event("event_msg", #"{"type":"item_completed","item":{"type":"CommandExecution","id":"cmd","command":"SECRET_COMMAND","aggregated_output":"PRIVATE_OUTPUT","status":"completed","exit_code":0}}"#, seconds: 1))
        log.consume(line: event("response_item", #"{"type":"reasoning","summary":[{"text":"PRIVATE_REASONING"}]}"#, seconds: 2))
        let snapshot = log.snapshot(title: "Project task")
        XCTAssertEqual(snapshot.id, "safe-id")
        XCTAssertEqual(snapshot.title, "Project task")
        XCTAssertEqual(snapshot.activities.first?.kind, .command)
        let encoded = String(decoding: try JSONEncoder().encode(snapshot), as: UTF8.self)
        for secret in ["PRIVATE_PROMPT", "SECRET_COMMAND", "PRIVATE_OUTPUT", "PRIVATE_REASONING"] {
            XCTAssertFalse(encoded.contains(secret))
        }
    }

    func testTokenOnlyUpdateDoesNotEraseLastKnownQuota() {
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("event_msg", #"{"type":"token_count","rate_limits":{"primary":{"used_percent":0,"window_minutes":300,"resets_at":2000000060}}}"#))
        log.consume(line: event("event_msg", #"{"type":"token_count","info":{"total_token_usage":{"total_tokens":999}},"rate_limits":null}"#, seconds: 1))
        XCTAssertEqual(log.snapshot().quota?.primary?.remainingPercent(at: now), 100)
        XCTAssertEqual(log.snapshot().quota?.reportedAt, now)
        XCTAssertEqual(log.snapshot().tokens?.total, 999)
    }

    func testOtherLimitBucketCannotOverwriteCodexQuota() {
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("event_msg", #"{"type":"token_count","rate_limits":{"limit_id":"codex","primary":{"used_percent":90,"window_minutes":300,"resets_at":2000000060}}}"#))
        log.consume(line: event("event_msg", #"{"type":"token_count","rate_limits":{"limit_id":"codex_other","primary":{"used_percent":10,"window_minutes":60,"resets_at":2000000060}}}"#, seconds: 1))
        XCTAssertEqual(log.snapshot().quota?.limitID, "codex")
        XCTAssertEqual(log.snapshot().quota?.primary?.usedPercent, 90)
        XCTAssertEqual(log.snapshot().quota?.reportedAt, now)
    }

    func testBlockingInputWaitsUntilItsMatchingOutputWithoutRetainingQuestions() throws {
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("event_msg", #"{"type":"task_started","turn_id":"one"}"#))
        log.consume(line: event("response_item", #"{"type":"function_call","name":"functions.request_user_input","call_id":"input-1","arguments":"PRIVATE_QUESTION"}"#, seconds: 1))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(100)), .waitingForInput)
        log.consume(line: event("response_item", #"{"type":"function_call_output","call_id":"other","output":"PRIVATE_OUTPUT"}"#, seconds: 2))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(3)), .waitingForInput)
        log.consume(line: event("response_item", #"{"type":"function_call_output","call_id":"input-1","output":"PRIVATE_REPLY"}"#, seconds: 4))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(5)), .running)
        let encoded = String(decoding: try JSONEncoder().encode(log.snapshot()), as: UTF8.self)
        for value in ["PRIVATE_QUESTION", "PRIVATE_OUTPUT", "PRIVATE_REPLY", "input-1"] { XCTAssertFalse(encoded.contains(value)) }
    }
    func testExplicitPermissionWaitIsClearedByNewTurnAndCompletion() {
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("event_msg", #"{"type":"task_started","turn_id":"one"}"#))
        log.consume(line: event("response_item", #"{"type":"function_call","name":"request_permissions","call_id":"permission"}"#, seconds: 1))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(2)), .waitingForApproval)
        log.consume(line: event("event_msg", #"{"type":"task_started","turn_id":"two"}"#, seconds: 3))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(4)), .running)
        log.consume(line: event("response_item", #"{"type":"function_call_output","call_id":"permission"}"#, seconds: 4))
        log.consume(line: event("event_msg", #"{"type":"task_complete","turn_id":"two"}"#, seconds: 5))
        log.consume(line: event("response_item", #"{"type":"function_call","name":"request_permissions","call_id":"late"}"#, seconds: 1))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(6)), .completed)
    }
    func testAsyncQuestionsAndShellEscalationAreNotGuessedToBeWaiting() {
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("event_msg", #"{"type":"task_started"}"#))
        log.consume(line: event("response_item", #"{"type":"function_call","name":"functions.request_user_input_async","call_id":"async"}"#, seconds: 1))
        log.consume(line: event("response_item", #"{"type":"function_call","name":"functions.exec_command","call_id":"shell","arguments":"require_escalated"}"#, seconds: 2))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(3)), .running)
    }
    func testParallelWaitsResolveIndividuallyAndAbortedTurnClearsAll() {
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("event_msg", #"{"type":"task_started"}"#))
        log.consume(line: event("response_item", #"{"type":"function_call","name":"request_user_input","call_id":"q"}"#, seconds: 1))
        log.consume(line: event("response_item", #"{"type":"function_call","name":"request_permissions","call_id":"p"}"#, seconds: 2))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(3)), .waitingForApproval)
        log.consume(line: event("response_item", #"{"type":"function_call_output","call_id":"p"}"#, seconds: 4))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(5)), .waitingForInput)
        log.consume(line: event("event_msg", #"{"type":"turn_aborted"}"#, seconds: 6))
        log.consume(line: event("response_item", #"{"type":"function_call_output","call_id":"q"}"#, seconds: 7))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(8)), .stopped)
    }
    func testLateBlockingCallCannotReviveTerminalTurnAndFutureCallCannotHideCurrentActivity() {
        var log = CodexTelemetryAccumulator(fileID: "fixture")
        log.consume(line: event("event_msg", #"{"type":"task_started"}"#), observedAt: now)
        log.consume(line: event("response_item", #"{"type":"function_call","name":"request_user_input","call_id":"future"}"#, seconds: 500), observedAt: now)
        XCTAssertEqual(log.snapshot().lastActivityAt, now)
        log.consume(line: event("event_msg", #"{"type":"task_complete"}"#, seconds: 1))
        log.consume(line: event("response_item", #"{"type":"function_call","name":"request_permissions","call_id":"late"}"#, seconds: 2))
        XCTAssertEqual(log.snapshot().phase(at: now.addingTimeInterval(3)), .completed)
    }
}
