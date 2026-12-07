# Tokenfield 额度桥接（Antigravity 插件）

将 Antigravity 当前消耗的 Token、请求次数以及 5h / 7d 额度进度实时写入 `~/.gemini/antigravity/plugin_data/tokenfield-quota/quota-bridge.json`，让 **额度终端（Tokenfield）** 在菜单栏灵动胶囊、经典状态栏与实时进度看板中直接显示当前消耗与剩余额度。

## 安装

```bash
bash ./install.sh
```

安装后会在 `~/.gemini/config/plugins/tokenfield-quota/` 注册插件，并立即完成首次同步。
