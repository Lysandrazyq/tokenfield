# Tokenfield

[简体中文](README.md) · **English**

> Glanceable progress. Effortless quota tracking. A native macOS companion built in Swift & SwiftUI for monitoring live AI coding agents, dual-arc 5h/7d quotas, multi-currency subscriptions, and **local SVG GitHub Profile Cards**.

[Download for Mac (v1.1.1 · Apple Silicon)](https://github.com/Lysandrazyq/tokenfield/releases/latest) · [Website](https://lysandrazyq.github.io/tokenfield/?lang=en) · [Changelog](CHANGELOG.md) · [Build Guide](docs/BUILD.en.md)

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
  <img src="site/assets/mac-live-progress-web.jpg" alt="Tokenfield Live Activity for macOS" width="49%" />
  <img src="site/assets/mac-overview-web.jpg" alt="Tokenfield Overview & Dual-Arc Quotas" width="49%" />
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="site/assets/sample-stats-en-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="site/assets/sample-stats-en.svg" />
    <img alt="Tokenfield AI Token Stats Card" src="site/assets/sample-stats-en.svg" width="49%" />
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="site/assets/sample-daily-en-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="site/assets/sample-daily-en.svg" />
    <img alt="Tokenfield Daily Usage Card" src="site/assets/sample-daily-en.svg" width="49%" />
  </picture>
</p>

---

## Highlights

### 1. GitHub Profile Token Cards (Off by Default)

> Aggregate daily token usage across all five AI coding tools, render static light & dark SVG cards locally on your Mac, and publish via your existing Git setup — numbers only, never prompts or code.

- **Customizable Agents & Range**: Pick which AI tools appear on your cards, auto-hide zero-usage tools, and choose any rolling window from **7 to 180 days** (quick presets for 7 / 14 / 30 / 60 / 90 days). Your local JSONL ledger always preserves all five sources so toggling never loses history.
- **Tailored Aesthetics & Privacy**: Optionally hide equivalent API cost to display your **Active Streak** instead; switch between 4 refined accent themes (*Ocean*, *Emerald*, *Violet*, *Amber*), two daily chart styles (*Bars* or *Heatmap Grid*), and Chinese or English SVG output with live side-by-side preview in Settings.
- **Static & Local by Design**: Equal-height `500×312` light and dark SVGs using system sans-serif typography, thousands separators, zero `<script>` tags, and zero third-party rendering servers.
- **One-Click `@2x` PNG Share Cards & Git Diagnostics**: Copy or save crisp Retina share cards without configuring Git, or run a read-only **Test Connection** check to verify your SSH key / credential helper in one click.
- **Your Git, Your Keys & Custom Sync Interval**: Writes only to `tokenfield/` and an idempotent daily ledger (`tokenfield/data/<device>.jsonl`), then runs `git add / commit / pull --rebase / push` using your existing SSH key or Git credential helper. Configure custom auto-publish intervals (30m / 1h / 3h / 6h / 12h / daily, or 15-minute increments up to 7 days) with zero empty commits. Never force-pushes and never touches credentials.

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
    <img alt="Tokenfield Daily Token Usage" src="tokenfield/daily.svg" width="49%" />
  </picture>
</p>
```

### 2. Live Progress Across 5 AI Agents & Menu Bar Capsule

| Tool | Local Read-Only Source |
| :--- | :--- |
| **Antigravity** | Local session summaries + open-source bridge plugin `antigravity-plugin/tokenfield-quota` |
| **Codex** | Read-only `~/.codex/sessions/` telemetry with Guardian approval grouping and live task phases |
| **Claude Code** | `~/.claude/projects/` live task phases & automatic daily token accounting (with subagents, streaming deduplication & prompt cache pricing) |
| **Gemini CLI** | `~/.gemini/tmp/` session activity & automatic daily token accounting (`input` / `cached` / `thoughts` / `output`) |
| **Cursor** | Local workspace activity metadata |

- Menu bar capsule splits up to **4 concurrent tasks independently** (`Agent·Stage`), paired with a crisp Control-Center-scale popover focusing strictly on live progress and pending approvals.
- Native approval & privilege-elevation alerts (e.g. `sudo` / Touch ID / permission prompts) jump straight to the requesting host app when clicked — strictly silent while displays sleep.
- Equal-weight multi-agent Overview grid with a built-in full-width **12-Week Consumption Heatmap & 24h Peak Distribution**, Dock-free by default, and native `SMAppService` launch at login.

### 3. Unified 5h / 7d Dual-Arc Quota Rings

- Outer arc tracks your 5-hour window; inner arc tracks your 7-day rolling limit — paired with native macOS desktop widgets.
- Low-quota alerts (20% / 10%), pre-reset unused quota reminders, 7-day usage timeline, and one-shot quota recovery notices.

### 4. Multi-Currency Ledger, Bilingual UI & Local Backups

- Track subscriptions, pay-as-you-go APIs, and balance accounts in **CNY / USD / JPY** with automatic reference exchange rates.
- Full **English & Simplified Chinese** interface (follows macOS language or switchable live in Settings).
- Built-in automatic snapshots, restore preview, JSON export/import, and folder sync between Mac and iPhone.

---

## Privacy First

- **Local-only processing**: All log parsing, pricing calculation, and SVG rendering happen strictly on your Mac. **Tokenfield never reads or uploads prompts, chat transcripts, source code, file paths, or command output.**
- **Zero credential handling**: GitHub Profile Cards are off by default, publish aggregate numbers only, and rely solely on your existing local Git authentication.

---

## Installation (macOS)

Requires **Apple Silicon (`arm64`)** and **macOS 14+**.

### Option 1: Install via Homebrew (Recommended)

```bash
brew install --cask lysandrazyq/tap/tokenfield
```

> On Homebrew 7+, if prompted about an untrusted third-party tap, run `brew trust lysandrazyq/tap` once first.

To upgrade later:

```bash
brew upgrade --cask lysandrazyq/tap/tokenfield
```

### Option 2: Download the DMG

1. Download `Tokenfield-1.1.1-macOS-arm64.dmg` from [GitHub Releases](https://github.com/Lysandrazyq/tokenfield/releases/latest).
2. Quit any previous version first, then drag **Tokenfield (`额度终端.app`)** into `Applications`.

> **First-Launch Note**: Open-source builds are ad-hoc signed (not Apple notarized). Verify the `.sha256` checksum if desired, then open **System Settings → Privacy & Security → Open Anyway**, or run `xattr -dr com.apple.quarantine "/Applications/额度终端.app"`.

---

## Build & Test from Source

```bash
# Run all native Swift tests (TokenfieldCore / Monitor / Backup / Quota / Installer)
zsh scripts/verify-tokenfield-native.zsh

# Build an Apple Silicon (arm64) macOS DMG
zsh ./打包Mac安装包.command
```

See [docs/BUILD.en.md](docs/BUILD.en.md) for full build details and [CREDITS.md](CREDITS.md) for third-party acknowledgments.
