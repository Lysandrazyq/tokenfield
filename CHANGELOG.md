# 更新日志 · Changelog

## v1.1.1（Build 10）— 2026-12-07

### 视觉、动效与性能大升级

- **macOS 26/27 Liquid Glass 视觉与 WindowServer 级零耗动效**：
  - 全面重调全应用物理弹簧曲线（`pageSpring` / `selectionSpring` / `interactiveSpring` / `pressSpring`），新增方向感知的液态切页转场、侧栏原生滑移高亮、卡片高光描边与悬停微浮、双弧环首次舒展扫描。
  - 呼吸状态点与多柱音波采用独立 `CALayer` 的 `CABasicAnimation`（直接在 WindowServer GPU 合成器运行，主线程 0 唤醒、稳态 CPU **0.0%–0.1%**），彻底消除高刷屏下的主线程布局循环卡顿；macOS 主场景改为严格单实例 `Window`，杜绝主窗口双开。
- **概览页重构：多智能体等权展示 + 1:1 正方形 12 周消耗热力图**：
  - 按用户在设置中勾选的全部智能体（Codex / Antigravity / Claude Code / Gemini CLI / Cursor）生成等权重 Bento 网格；Codex 5h 与 7d 剩余平起平坐大字号呈现，内置 5h/7d 不对称双弧环。
  - **近 12 周消耗热力图与 24 小时高峰时段分布直接进驻概览页**：采用单次 GPU `Canvas` 绘制严格 **1:1 正方形**贡献格（GitHub / Codex 同款比例）与后台异步缓存，宽屏下与 24 小时高峰图并排对齐，支持鼠标悬停任意日期格与柱条浮现详细消耗与触顶读数。
- **菜单栏胶囊多任务独立分格 & 原生字号精简弹窗**：
  - 支持最多 **4 个并发独立任务分格**（例如 2 个 Codex + 1 个 Antigravity 同时展示为 3 格），每格清晰标明 `Agent 简写·极简阶段`（如 `Codex·命令 | Codex·审批 | AGY·工具`）。
  - 点击展开弹窗全面对齐 macOS 原生标准语义字号（`.headline` / `.body` / `.callout` / `.subheadline` / `.caption`）与原生宽度（`340pt`），砍掉冗长步骤流水账，置顶醒目展示待审批 / 管理员权限申请卡片，点击任一任务一键切回对应宿主应用。
- **全源审批 / 管理员提权系统通知直达宿主应用**：
  - 监测到任意 Agent 等待审批、请求管理员权限/系统解锁（如 `sudo` / 密码 / Touch ID / Apple Watch）或等待确认时，息屏静默守护下立即弹出 macOS 系统通知（宿主已在前台时不打扰）；点击通知直接拉起并聚焦对应宿主应用窗口。
- **GitHub 主页卡片支持自定义定时自动同步间隔**：
  - 可自由选择每 30 分钟 / 1 小时 / 3 小时 / 6 小时 / 12 小时 / 每天一次，或按 15 分钟步进自定义（15 分钟–7 天），始终原地覆盖 4 张 SVG 与单设备 JSONL 账本，无数据变化时不产生空提交。

## v1.1.0（Build 8）— 2026-12-07

### 新增与增强

- **Claude Code 与 Gemini CLI 本地日志全量 Token 自动统计（四源全自动）**：
  - `ClaudeCodeLogReader` 现支持带文件指纹缓存的流式全量扫描 `~/.claude/projects/`（含子代理日志），按 `message.id` / `requestId` 去重避免流式多行重复累计，按本地时区日界精准汇总 `input` / `cache_creation` / `cache_read` / `output` Token 并自动计入等价 API 价值。
  - `GeminiCLILogReader` 现支持增量扫描 `~/.gemini/tmp/*/chats/*.json`，提取每轮 `input` / `cached` / `output` / `thoughts` / `tool` Token 与模型名，自动汇入 GitHub 主页每日双卡片与多设备 JSONL 账本。
  - macOS App Sandbox 精确增补 `/.claude/projects/` 与 `/.gemini/tmp/` 只读放行（绝不访问认证、凭据或配置文件），安装后即可自动发现，无需手动配置目录。
- **支持 Homebrew Cask 一行安装**：
  - 发布官方 Homebrew Tap（`Lysandrazyq/homebrew-tap`），macOS 开发者可直接通过 `brew install --cask lysandrazyq/tap/tokenfield` 一键安装与更新。

## v1.0.1（Build 7）— 2026-12-07

### 新增与修复

- **首次启动三步新手引导**：macOS 与 iOS 均可在启动时通过原生三步向导完成「语言与默认币种确认 → 本地 Agent 与工作空间选择 → 就绪总览」，并支持一键开启分步交互引导；随时可在「设置 → 重开新手引导」重新打开。静默后台自启（`--background`）保持不弹窗。
- **启动自动读取系统语言与默认币种**：首次启动自动读取系统语言和系统货币（支持 `CNY` / `USD` / `JPY`）；若读取不到或暂不支持，自动按语言降级为「简体中文 + 人民币」或「English + USD」。设置页外观卡片常驻默认显示币种切换。
- **修复 Antigravity Token 统计偏低（1%）的问题**：
  - `AntigravityLogReader` 与 `tokenfield-quota` 插件（v1.1.0）现将 `cache_read_tokens` 纳入总 Token 口径（与 Codex 保持一致），并增量扫描全部历史会话按本地时区生成每日明细。
  - 修复 GitHub 主页卡片聚合器此前仅读取单日数据、缓存输入计价偏差的问题；`GitHubCardLedger.upsert` 按来源合并，回填 Antigravity 历史数据时不再影响同日 Codex 历史记录。
  - 自动过滤过期超过 12 小时或陈旧超过 48 小时的 5h/7d 采样，看板与菜单栏胶囊优雅回退展示实时 Token 消耗。

## v1.0.0（Build 1）— 2026-12-06（首个开源正式版）

Tokenfield（额度终端）首个开源正式版发布，面向 Apple Silicon（`arm64`）macOS 14+，纯本地只读、零对话上传。

### 核心功能

- **五源 AI 编程助手实时进度与菜单栏灵动胶囊**：原生只读监测 Antigravity / Codex / Claude Code / Gemini CLI / Cursor 活跃阶段与并行任务数，支持默认不常驻 Dock 栏、原生 `SMAppService` 静默开机自启与息屏静默通知。
- **5h / 7d 双弧额度环与提醒**：外弧 5 小时窗口、内弧 7 天窗口，配套桌面双弧小组件、低位提醒（20% / 10%）、窗口重置防浪费提醒、今日 / 近 7 天时间轴与一次性恢复通知。
- **GitHub 主页每日 Token 双卡片（默认关闭）**：纯本地静态渲染 `500×312` 等高浅/深色 SVG，支持自选展示 Agent、自动隐藏 0 消耗工具、自定义 7–180 天范围、4 套明暗配色、柱状图/热力格双样式、隐藏等价金额改显连续活跃天数（Streak）、中/英文卡片输出与设置页实时预览；底层按日幂等写入本地 JSONL 账本，走本机 SSH Key / Git 凭据助手推送，绝不接触凭据、绝不 force push。
- **一键导出 `@2x` 高清 PNG 分享图 & Git 只读连通诊断**：无需配置 Git 仓库也能复制或保存高清 Retina 分享图；绑定仓库后支持只读「测试连接」一键排查 `.git`、`origin` 与本机认证状态。
- **原生苹果风中/英双语界面**：内置 Apple String Catalog，支持跟随系统语言或在设置页实时切换「简体中文 / English」，配套双语 README、构建文档与 GitHub Pages 官网。
- **多币种订阅账本与备份恢复中心**：支持 CNY / USD / JPY 自动参考汇率换算、月度账单、自动本机快照、恢复前预览、JSON 迁移与共享文件夹同步。
