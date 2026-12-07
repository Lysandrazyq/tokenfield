# Tokenfield（额度终端）

**简体中文** · [English](README.en.md)

> 抬眼看进度，顺手查额度。面向 macOS（Apple 芯片）的原生 Swift / SwiftUI 多 AI 编程工具进度、双弧额度、订阅账本与 **GitHub 主页每日 Token 卡片**终端。

[下载 Mac 正式版（v1.2.0 · arm64）](https://github.com/Lysandrazyq/tokenfield/releases/latest) · [官网](https://lysandrazyq.github.io/tokenfield/) · [更新日志](CHANGELOG.md) · [构建说明](docs/BUILD.md)

<p>
  <a href="https://www.producthunt.com/products/tokenfield?embed=true&amp;utm_source=badge-featured&amp;utm_medium=badge&amp;utm_campaign=badge-tokenfield" target="_blank" rel="noopener noreferrer">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://api.producthunt.com/widgets/embed-image/v1/featured.svg?post_id=1345909&amp;theme=dark" />
      <source media="(prefers-color-scheme: light)" srcset="https://api.producthunt.com/widgets/embed-image/v1/featured.svg?post_id=1345909&amp;theme=neutral" />
      <img alt="Tokenfield - Track AI coding agents, 5h/7d quotas &amp; GitHub cards on Mac | Product Hunt" width="250" height="54" src="https://api.producthunt.com/widgets/embed-image/v1/featured.svg?post_id=1345909&amp;theme=neutral" />
    </picture>
  </a>
</p>

<p align="center">
  <img src="site/assets/mac-live-progress-web.jpg" alt="Tokenfield Mac 实时进度界面" width="49%" />
  <img src="site/assets/mac-overview-web.jpg" alt="Tokenfield Mac 概览与双弧额度" width="49%" />
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="site/assets/sample-stats-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="site/assets/sample-stats.svg" />
    <img alt="Tokenfield GitHub 卡片总量示例" src="site/assets/sample-stats.svg" width="49%" />
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="site/assets/sample-daily-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="site/assets/sample-daily.svg" />
    <img alt="Tokenfield GitHub 卡片每日趋势示例" src="site/assets/sample-daily.svg" width="49%" />
  </picture>
</p>

---

## 核心特性

### 1. GitHub 主页每日 Token 卡片（默认关闭）

> 全量统计五个 AI 工具每日 token 消耗，纯本地生成明暗 SVG 推至 GitHub 主页，只含聚合数字，绝不上传任何对话内容。

- **自定义展示工具与天数**：可自由勾选要展示的 AI 工具、一键「自动隐藏 0 消耗工具」，并自由定制近 7 / 14 / 30 / 60 / 90 天（最高 180 天）统计范围；底层 JSONL 账本始终完整保留全量 5 源历史。
- **隐私与颜值自由搭配**：可选隐藏「等价 API 价值」金额并自动切换为「连续活跃天数（Streak）」；内置 4 套主题色（静谧蓝 / 翡翠绿 / 极客紫 / 暖琥珀）与每日图双风格（柱状图 / 热力格子），设置页支持深/浅色实时并排预览。
- **纯本地静态渲染**：两张 `500×312` 等高浅/深色 SVG，系统无衬线字体、千分位分隔、零内嵌脚本、不依赖任何外部渲染服务。
- **本机 Git 推送，不接触凭据**：写入目标仓库的 `tokenfield/` 目录与按日幂等更新的 `tokenfield/data/<设备名>.jsonl` 账本后，通过本机已有 SSH Key 或 Git 凭据助手执行 `git add / commit / pull --rebase / push`（绝不 force push，任何失败在 UI 明确提示）。
- **免配 Git 一键导出 `@2x` 高清分享图 & Git 一键连通测试**：无需配置仓库也能复制或保存高清 PNG 分享卡片；绑定仓库后支持只读「测试连接」秒检本机 Git 认证。
- **一键复制 README 引用代码 & 自定义定时同步**：设置页提供两列等高并排并适配 GitHub 深浅色模式的 `<picture>` 代码，支持自定义自动同步间隔（30 分钟 / 1 小时 / 3 小时 / 6 小时 / 12 小时 / 每天，或 15 分钟步进微调，数据无变化不产生空提交，不创建 `launchd`）。

```html
<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="tokenfield/stats-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="tokenfield/stats.svg" />
    <img alt="Tokenfield AI Token Stats" src="tokenfield/stats.svg" width="49%" />
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="tokenfield/daily-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="tokenfield/daily.svg" />
    <img alt="Tokenfield 60-Day Daily Token Usage" src="tokenfield/daily.svg" width="49%" />
  </picture>
</p>
```

### 2. 五源 Agent 实时进度与菜单栏灵动胶囊

| 来源 | 监测方式（纯本机只读） |
| :--- | :--- |
| **Antigravity** | 本地会话摘要 + 开源桥接插件 `antigravity-plugin/tokenfield-quota`（5h/7d 消耗与本轮/今日 Token） |
| **Codex** | `~/.codex/sessions/` 只读遥测，自动归并 Guardian 审批日志，区分执行命令 / 查阅文件 / 联网检索 / 等待审批等状态 |
| **Claude Code** | `~/.claude/projects/` 实时阶段与全量每日 Token 自动统计（含子代理、流式去重与缓存 Token 计价） |
| **Gemini CLI** | `~/.gemini/tmp/` 会话状态与全量每日 Token 自动统计（`input` / `cached` / `thoughts` / `output`） |
| **Cursor** | 本地工作区活跃状态元数据 |

- 菜单栏灵动胶囊支持最多 **4 项并发任务独立分格**（标明 `Agent 简写·状态`），展开弹窗采用系统小组件级大字号直给当前进展与审批/权限申请，一键切回宿主应用。
- 任意 Agent 请求审批、管理员权限（如 `sudo` / 密码 / Touch ID）或等待确认时发送 macOS 通知，**点击通知直接跳回对应宿主应用**（息屏期间严格静默，绝不亮屏）。
- 概览页按勾选平等展示所有智能体，并内置满宽交互式 **近 12 周消耗热力图与 24 小时高峰时段分布**。

### 3. 统一 5h / 7d 双弧额度环与提醒

- 外环 / 上弧显示 5 小时窗口、内环 / 下弧显示 7 天窗口，配套 macOS 桌面小组件。
- 支持 20% / 10% 低位提醒、窗口重置防浪费提醒、今日 / 近 7 天额度时间轴以及一次性额度恢复提醒。
- 息屏期间自动静默即时本地通知，避免误唤醒显示器。

### 4. 多币种订阅账本与备份恢复中心

- 集中管理会员订阅、按量付费与余额账户，支持 **CNY / USD / JPY** 自动参考汇率换算、费用对比与月度账单。
- 内置自动本机快照、恢复前变化预览、JSON 导入导出，以及 Mac / iPhone 共享文件夹同步。

---

## 隐私与安全承诺

- **本地优先，零对话上传**：所有日志解析与卡片生成均在本机运行，**绝不读取或上传任何对话正文、提示词、源码、文件路径或命令输出**。
- **不存 GitHub 凭据**：GitHub 主页卡片功能默认关闭，仅推送聚合数字（日期、token 数、等价 API 价值）；推送完全走本机 Git 认证，应用不接触任何 Token 或密码。

---

## 安装 Mac 版

支持 **Apple 芯片（`arm64`）**，需要 **macOS 14+**。

### 方式一：Homebrew 一行安装（推荐）

```bash
brew install --cask lysandrazyq/tap/tokenfield
```

> 如使用 Homebrew 7+ 且提示首次信任第三方 Tap，先执行一次 `brew trust lysandrazyq/tap` 即可。

后续升级直接执行：

```bash
brew upgrade --cask lysandrazyq/tap/tokenfield
```

### 方式二：下载 DMG 安装包

1. 前往 [Releases](https://github.com/Lysandrazyq/tokenfield/releases/latest) 下载 `Tokenfield-1.2.0-macOS-arm64.dmg`。
2. 更新前请先正常退出旧版应用，将「额度终端.app」拖入 `Applications`（包内附带「卸载旧版本.app」，移走旧副本时保留账本与设置）。

> **首次打开说明**：当前开源发行包采用本机临时签名（未经过 Apple 公证）。首次打开如遇系统提示，可先核对 `.sha256` 校验和，再在「系统设置 → 隐私与安全性」点击「仍要打开」，或在终端执行 `xattr -dr com.apple.quarantine "/Applications/额度终端.app"`。

---

## 从源码构建与测试

```bash
# 运行全部原生单元测试（TokenfieldCore / Monitor / Backup / Quota / Installer）
zsh scripts/verify-tokenfield-native.zsh

# 构建 Apple Silicon (arm64) Mac DMG 安装包
zsh ./打包Mac安装包.command
```

更多构建细节见 [docs/BUILD.md](docs/BUILD.md)，第三方图标与致谢见 [CREDITS.md](CREDITS.md)。
