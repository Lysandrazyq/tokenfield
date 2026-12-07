# Building Tokenfield

[简体中文](BUILD.md) · **English**

Tokenfield is built natively with SwiftUI and local Swift Packages. Minimum deployment targets are **macOS 14** and **iOS 17**. Prebuilt Apple Silicon (`arm64`) macOS releases are distributed via GitHub Releases and Homebrew (`brew install --cask lysandrazyq/tap/tokenfield`); the iOS companion can be built directly from Xcode with your own signing team.

## Running & Packaging

Open `native-ios/Tokenfield.xcodeproj` in Xcode:
- Select the `TokenfieldMac` scheme for macOS.
- Select the `Tokenfield` scheme for iOS.

To package a macOS Release DMG from the repository root:

```sh
zsh './打包Mac安装包.command'
```

Artifacts are written to `releases/` along with a `.sha256` checksum file. The packaging script uses ad-hoc signing without Apple notarization. If you wish to distribute with Developer ID signing, notarization, or iCloud entitlements, configure your own signing team locally and never commit certificates or private configs.

## Running Native Tests

```sh
zsh scripts/verify-tokenfield-native.zsh
```

Or run individual Swift packages:

```sh
swift test --package-path native-ios/Packages/TokenfieldCore
swift test --package-path native-ios/Tests/MacMonitor
swift test --package-path native-ios/Tests/MacQuotaAlerts
swift test --package-path native-mac-installer
```

## Privacy & Data Boundaries

Local agent monitors inspect only session metadata and aggregate token counters (from Codex `~/.codex/sessions/`, Antigravity `~/.gemini/antigravity/`, Claude Code `~/.claude/projects/`, Gemini CLI `~/.gemini/tmp/`, and Cursor workspace metadata) — never authentication tokens, prompts, or source files. Exchange-rate updates request only public currency pairs without transmitting account or usage data. All app data stays local on device by default.
