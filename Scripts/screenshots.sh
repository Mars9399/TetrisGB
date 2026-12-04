#!/bin/bash
# 模拟器截图脚本（Brick Game 掌机外观）
#
# 关键点：`xcrun simctl launch <device> <bundle> <args...>` 一旦带启动参数，
# 模拟器不会把 App 推到前台，`simctl io screenshot` 截到的是 SpringBoard。
# 因此截图配置改为预写 UserDefaults（Library/Preferences/<bundle>.plist），
# App 在 init 中读取 gb.screenshot.* 键，launch 时不带任何参数。
#
# 用法：
#   ./Scripts/screenshots.sh            # 生成全部截图
#   ./Scripts/screenshots.sh menu       # 只截菜单
#   ./Scripts/screenshots.sh game       # 只截对局
#   ./Scripts/screenshots.sh state      # 只截状态面板
#   ./Scripts/screenshots.sh docs       # 把 screenshots/ 同步到 docs/screenshots/（不需要模拟器）
#
# 任何一张截图失败都会累计到 FAILURES 并以非 0 退出，不会静默报成功。
set -uo pipefail

export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer

BUNDLE="com.workbuddy.tetrisgb"
DEVICE="${SIM_DEVICE:-booted}"
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
# 自动定位最新的 Debug 产物（DerivedData 目录名带哈希，clean 后会变）；可用 APP_PATH 覆盖
DEFAULT_APP=$(ls -d "$HOME"/Library/Developer/Xcode/DerivedData/TetrisGB-*/Build/Products/Debug-iphonesimulator/TetrisGB.app 2>/dev/null | head -1)
APP_PATH="${APP_PATH:-${DEFAULT_APP:-}}"
OUT_DIR="$PROJECT_DIR/screenshots"
WAIT="${SHOT_WAIT:-6}"
FAILURES=0

mkdir -p "$OUT_DIR"

# 启动前把环境检查清楚，避免「12 张全失败却打印完成」
preflight() {
  if [ ! -d "$APP_PATH" ]; then
    echo "✗ 找不到 App：$APP_PATH" >&2
    echo "  先跑一次 ./Scripts/check-all.sh 或 xcodebuild 生成 Debug 产物。" >&2
    exit 1
  fi

  local runtimes devices
  runtimes=$(xcrun simctl list runtimes 2>/dev/null || true)
  if ! grep -q "com.apple.CoreSimulator.SimRuntime" <<<"$runtimes"; then
    echo "✗ 没有可用的 iOS Simulator runtime（simctl list runtimes 为空）。" >&2
    echo "  到 Xcode → Settings → Components 重新下载 iOS runtime 后重试。" >&2
    exit 1
  fi

  devices=$(xcrun simctl list devices 2>/dev/null || true)
  if ! grep -q "(Booted)" <<<"$devices"; then
    echo "✗ 没有已启动的模拟器设备（No devices are booted）。" >&2
    echo "  用 xcrun simctl boot <UDID> 启动，或在 Xcode 里打开 Simulator。" >&2
    exit 1
  fi
}

# 模拟器刚 boot / runtime 刚挂载后，首次安装启动会长时间停在 LaunchScreen，
# 第一张容易截到纯白启动屏。先空跑一轮让 SpringBoard 完成初始化。
warmup() {
  xcrun simctl terminate "$DEVICE" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl uninstall "$DEVICE" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl install "$DEVICE" "$APP_PATH" >/dev/null 2>&1 || true
  xcrun simctl launch "$DEVICE" "$BUNDLE" >/dev/null 2>&1 || true
  sleep 3
  xcrun simctl terminate "$DEVICE" "$BUNDLE" >/dev/null 2>&1 || true
}

prefs_path() {
  local data
  data=$(xcrun simctl get_app_container "$DEVICE" "$BUNDLE" data 2>/dev/null) || return 1
  echo "$data/Library/Preferences/$BUNDLE.plist"
}

fail_shot() {
  echo "  ✗ $1：$2" >&2
  FAILURES=$((FAILURES + 1))
  return 1
}

# shot <文件名> [plist 设置...]
# 每个设置形如 "key:type:value"，type 为 string / bool / int
shot() {
  local name="$1"; shift

  xcrun simctl terminate "$DEVICE" "$BUNDLE" >/dev/null 2>&1 || true
  sleep 1
  xcrun simctl uninstall "$DEVICE" "$BUNDLE" >/dev/null 2>&1 || true
  xcrun simctl install "$DEVICE" "$APP_PATH" >/dev/null 2>&1 \
    || fail_shot "$name.png" "install 失败" || return 1

  local plist
  plist=$(prefs_path) || fail_shot "$name.png" "拿不到 App data container" || return 1
  mkdir -p "$(dirname "$plist")"

  local cmds=(-c 'Clear dict')
  local item key type value
  for item in "$@"; do
    key="${item%%:*}"
    type="${item#*:}"; type="${type%%:*}"
    value="${item##*:}"
    case "$type" in
      bool)   cmds+=(-c "Add $key bool $value") ;;
      int)    cmds+=(-c "Add $key integer $value") ;;
      *)      cmds+=(-c "Add $key string $value") ;;
    esac
  done
  /usr/libexec/PlistBuddy "${cmds[@]}" "$plist" >/dev/null 2>&1 \
    || fail_shot "$name.png" "写入 gb.screenshot.* 配置失败" || return 1

  xcrun simctl launch "$DEVICE" "$BUNDLE" >/dev/null 2>&1 \
    || fail_shot "$name.png" "launch 失败" || return 1
  sleep "$WAIT"
  xcrun simctl io "$DEVICE" screenshot "$OUT_DIR/$name.png" >/dev/null 2>&1 \
    || fail_shot "$name.png" "screenshot 失败" || return 1
  echo "  ✓ $name.png"
}

which_part="${1:-all}"

# 把生成好的截图映射到 README 用的文件名（不需要模拟器）
if [ "$which_part" = "docs" ]; then
  DOC_DIR="$PROJECT_DIR/docs/screenshots"
  mkdir -p "$DOC_DIR"
  copy_shot() {
    if [ -f "$OUT_DIR/$1" ]; then
      cp "$OUT_DIR/$1" "$DOC_DIR/$2"
      echo "  ✓ $2"
    else
      echo "  - 跳过 $2（缺 $1，先跑 ./Scripts/screenshots.sh all）"
    fi
  }
  echo "同步到 docs/screenshots："
  copy_shot 01-menu-yellow.png    01-menu.png
  copy_shot 10-game-yellow.png    02-game.png
  copy_shot 20-pause-yellow.png   03-pause.png
  copy_shot 21-gameover-yellow.png 04-gameover.png
  copy_shot 22-win-yellow.png     05-clear.png
  copy_shot 02-menu-pink.png      06-menu-pink.png
  copy_shot 11-game-pink.png      07-game-pink.png
  copy_shot 23-toast-yellow.png   08-toast.png
  copy_shot 12-game-blue.png      09-game-blue.png
  copy_shot 03-menu-mint.png      10-menu-mint.png
  copy_shot 04-menu-gray.png      11-menu-gray.png
  copy_shot 13-game-orange.png    12-game-orange.png
  copy_shot 14-game-8x16.png      13-game-8x16.png
  echo "完成：$DOC_DIR"
  exit 0
fi

preflight
warmup

if [ "$which_part" = "all" ] || [ "$which_part" = "menu" ]; then
  echo "菜单："
  shot 01-menu-yellow "gb.consoleColor:string:yellow"
  shot 02-menu-pink   "gb.consoleColor:string:pink"
  shot 03-menu-mint   "gb.consoleColor:string:mint"
  shot 04-menu-gray   "gb.consoleColor:string:gray"
fi

if [ "$which_part" = "all" ] || [ "$which_part" = "game" ]; then
  echo "对局："
  shot 10-game-yellow "gb.consoleColor:string:yellow" "gb.screenshot.autostart:bool:true" "gb.screenshot.demo:bool:true"
  shot 11-game-pink   "gb.consoleColor:string:pink"   "gb.screenshot.autostart:bool:true" "gb.screenshot.demo:bool:true"
  shot 12-game-blue   "gb.consoleColor:string:blue"   "gb.screenshot.autostart:bool:true" "gb.screenshot.demo:bool:true"
  shot 13-game-orange "gb.consoleColor:string:orange" "gb.screenshot.autostart:bool:true" "gb.screenshot.demo:bool:true"
  shot 14-game-8x16 "gb.consoleColor:string:yellow" "gb.screenshot.autostart:bool:true" "gb.screenshot.demo:bool:true" "gb.screenshot.field:string:8x16"
fi

if [ "$which_part" = "all" ] || [ "$which_part" = "state" ]; then
  echo "状态面板："
  shot 20-pause-yellow "gb.consoleColor:string:yellow" "gb.screenshot.autostart:bool:true" "gb.screenshot.demo:bool:true" "gb.screenshot.pause:bool:true"
  shot 21-gameover-yellow "gb.consoleColor:string:yellow" "gb.screenshot.autostart:bool:true" "gb.screenshot.gameover:bool:true"
  shot 22-win-yellow "gb.consoleColor:string:yellow" "gb.screenshot.autostart:bool:true" "gb.screenshot.win:bool:true"
  shot 23-toast-yellow "gb.consoleColor:string:yellow" "gb.screenshot.autostart:bool:true" "gb.screenshot.demo:bool:true" "gb.screenshot.toast:bool:true"
fi

if [ "$FAILURES" -gt 0 ]; then
  echo "完成，但有 $FAILURES 张截图失败；输出目录：$OUT_DIR" >&2
  exit 1
fi
echo "完成，输出目录：$OUT_DIR"
