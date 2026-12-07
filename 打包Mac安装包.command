#!/bin/zsh
set -eu

task_root="${0:A:h}"
source "$task_root/scripts/select-xcode.zsh"
cd "$task_root"
task_derived="${TOKENFIELD_MAC_RELEASE_DERIVED_DATA:-$task_root/.build/MacReleaseDerivedData}"
task_product="$task_derived/Build/Products/Release/TokenfieldMac.app"
task_log="$task_root/.build/logs/mac-dmg-release-build.log"
mkdir -p "$task_root/.build/logs" "$task_root/releases"

print '正在构建 Mac 版（Apple 芯片 arm64）…'
if ! /usr/bin/xcodebuild \
    -project "$task_root/native-ios/Tokenfield.xcodeproj" \
    -scheme TokenfieldMac -configuration Release \
    -destination 'generic/platform=macOS' \
    -derivedDataPath "$task_derived" \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=NO \
    CODE_SIGNING_ALLOWED=NO \
    clean build > "$task_log" 2>&1; then
    print "编译没有完成，日志：$task_log"
    /usr/bin/tail -n 35 "$task_log"
    exit 1
fi

task_version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$task_product/Contents/Info.plist")
task_build=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$task_product/Contents/Info.plist")
task_temp_base="${TMPDIR:-/tmp}"
task_staging=$(/usr/bin/mktemp -d "${task_temp_base%/}/tokenfield-dmg.XXXXXX")
trap '/bin/rm -rf "$task_staging"' EXIT
task_volume="$task_staging/volume"
task_app="$task_volume/额度终端.app"
task_dmg="$task_root/releases/额度终端-$task_version-macOS-arm64.dmg"
mkdir -p "$task_volume"

# 临时目录不受 Desktop 文件服务影响，避免 FinderInfo 破坏签名。
/usr/bin/ditto --noextattr --norsrc "$task_product" "$task_app"
/usr/bin/xattr -dr com.apple.FinderInfo "$task_app"
# The local ad-hoc signer produces one requirement per slice. TCC records the native slice.
/bin/zsh "$task_root/scripts/build-tokenfield-approval-observer.zsh" "$task_app" arm64
/bin/zsh "$task_root/scripts/sign-tokenfield-mac.zsh" "$task_app"
/usr/bin/lipo "$task_app/Contents/MacOS/TokenfieldMac" -verify_arch arm64
task_extension_executable="$task_app/Contents/PlugIns/TokenfieldMacActivity.appex/Contents/MacOS/TokenfieldMacActivity"
/usr/bin/lipo "$task_extension_executable" -verify_arch arm64
task_observer_executable="$task_app/Contents/Helpers/TokenfieldApprovalObserver.app/Contents/MacOS/TokenfieldApprovalObserver"
/usr/bin/lipo "$task_observer_executable" -verify_arch arm64
/bin/ln -s /Applications "$task_volume/Applications"

print '正在构建旧版本卸载助手…'
/bin/zsh "$task_root/scripts/build-mac-uninstaller.zsh" "$task_volume" "$task_version" "$task_build"

/bin/cat > "$task_volume/安装说明.txt" <<TEXT
额度终端（Tokenfield ${task_version}）· Mac 开源版（Apple 芯片）

安装方法
1. 如果之前装过旧版额度终端，请先正常退出原应用。
2. 如需清理历史旧副本，双击「卸载旧版本.app」，勾选要移走的旧应用并确认（不会删除你的账本与设置）。
3. 将「额度终端.app」拖进旁边的「Applications」文件夹。
4. 从「应用程序」打开「额度终端」，即可开始使用。
5. 安装后可以推出此磁盘映像，无需安装 Xcode。

系统要求
macOS 14 或更新版本，仅支持 Apple 芯片（Apple Silicon / arm64）。

核心功能
- 五源 AI 编程助手实时进度与菜单栏灵动胶囊：支持 Antigravity、Codex、Claude Code、Gemini CLI 与 Cursor，绝不保存聊天正文或源码。
- 统一 5h / 7d 双弧额度环与桌面小组件：支持低位提醒、防浪费提醒与恢复通知。
- GitHub 主页每日 Token 双卡片（默认关闭）：纯本地静态渲染明暗 SVG，支持自定义展示 Agent / 天数 / 配色 / 样式、一键导出 @2x 高清 PNG 分享图与只读 Git 连通测试。
- 原生中/英双语界面、多币种订阅账本与本地备份恢复中心。

首次打开
本安装包采用本机临时签名（未经过苹果公证）。若 macOS 提示无法验证开发者，请核对 .sha256 校验和后，在「系统设置 → 隐私与安全性」点击「仍要打开」。

数据与隐私
所有日志解析与卡片渲染均在你的 Mac 本地完成，绝不上传任何对话正文、提示词或 Git 凭据。
TEXT

/usr/bin/hdiutil create -volname '额度终端' -srcfolder "$task_volume" \
    -format UDZO -imagekey zlib-level=9 -ov "$task_dmg"
/usr/bin/hdiutil verify "$task_dmg"
(
    cd "$task_root/releases"
    /usr/bin/shasum -a 256 "${task_dmg:t}" > "${task_dmg:t}.sha256"
    /usr/bin/shasum -a 256 -c "${task_dmg:t}.sha256"
)
if [[ "${TOKENFIELD_SKIP_RELEASE_PRUNE:-0}" != 1 ]]; then
    /bin/zsh "$task_root/scripts/prune-mac-releases.zsh" "$task_root/releases"
    print '安装包目录仅保留最新两版及各自的校验文件。'
fi
print "已生成：$task_dmg"
print '这是尚未公证的本地测试包；正式分发和 iCloud 需要开发者签名与苹果公证。'
