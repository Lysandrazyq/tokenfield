---
name: tokenfield-quota
description: Sync Antigravity token usage and 5h/7d quota consumption to Tokenfield (额度终端) for display in the macOS menu bar capsule and status reminders.
---

# Tokenfield 额度桥接（Antigravity Plugin）

此插件通过 Antigravity 生命周期钩子（`SessionStart` / `PostInvocation` / `Stop`）在每次对话执行后自动更新 `~/.gemini/antigravity/plugin_data/tokenfield-quota/quota-bridge.json`，供额度终端（Tokenfield）菜单栏灵动胶囊、经典状态栏与「实时进度」面板零延迟读取。

## 手动同步或查看当前桥接数据

需要立刻刷新并查看同步结果时，在插件根目录运行：

```bash
node ~/.gemini/config/plugins/tokenfield-quota/scripts/sync-quota.mjs manual --print
```

## 隐私说明

- 仅提取数值型指标：当前模型名、输入/输出/缓存命中 Token 数、请求次数及 5h/7d 额度百分比与重置时间。
- 绝不记录或传输对话正文、代码内容、账号邮箱或认证密钥。
