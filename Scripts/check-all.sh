#!/bin/bash
# 一键自检：引擎逻辑 → 脚本语法 → Debug 编译 → 部署目标 → Release 编译 → 签名配置
# 同时把「代码告警」当成失败条件，防止警告回归。不依赖模拟器 runtime。
set -uo pipefail

export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 1

DESTINATION="platform=iOS Simulator,name=iPhone 17"
FAILED=0
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT

step() { printf '\n=== %s ===\n' "$1"; }

# Xcode 27 的 appintentsmetadataprocessor 会打印一条与代码无关的信息性日志，
# 排除它之后，任何 warning 都应该被当作回归处理。
check_warnings() {
  local label="$1" count
  count=$(grep -E "warning:" "$LOG" | grep -v "appintentsmetadataprocessor" | wc -l | tr -d ' ' || true)
  if [ "${count:-0}" -eq 0 ]; then
    # 全角冒号必须紧跟在 ${label} 后面用花括号隔断，bash 3.2 会把它吞进变量名
    echo "✓ ${label}：0 条代码告警"
  else
    echo "✗ ${label}：${count} 条代码告警"
    grep -E "warning:" "$LOG" | grep -v "appintentsmetadataprocessor" | head -10
    FAILED=1
  fi
}

step "引擎逻辑自检"
if ./Scripts/run-engine-tests.sh >"$LOG" 2>&1; then
  echo "✓ $(grep -c '  ok ' "$LOG" || true) 条断言全部通过"
else
  echo "✗ 引擎自检失败"
  tail -20 "$LOG"
  FAILED=1
fi

step "脚本语法"
if bash -n Scripts/screenshots.sh && bash -n Scripts/run-engine-tests.sh && bash -n Scripts/check-all.sh; then
  echo "✓ 脚本语法通过"
else
  echo "✗ 脚本语法失败"
  FAILED=1
fi

# Xcode 27 的 SwiftUI 宏服务器偶发 "StateMacro could not be found"；
# 不清 DerivedData 的话连增量编译都会误报，所以每次全量重建。
step "Debug 编译（清 DerivedData 规避宏工具链偶发问题）"
rm -rf "$HOME"/Library/Developer/Xcode/DerivedData/TetrisGB-*
if xcodebuild -project TetrisGB.xcodeproj -scheme TetrisGB -destination "$DESTINATION" \
     -configuration Debug build CODE_SIGNING_ALLOWED=NO >"$LOG" 2>&1; then
  echo "✓ Debug BUILD SUCCEEDED"
  check_warnings "Debug"
else
  echo "✗ Debug 编译失败"
  grep -E "error:" "$LOG" | head -20
  FAILED=1
fi

step "部署目标"
APP=$(ls -d "$HOME"/Library/Developer/Xcode/DerivedData/TetrisGB-*/Build/Products/Debug-iphonesimulator/TetrisGB.app 2>/dev/null | head -1)
if [ -n "$APP" ]; then
  MIN=$(plutil -extract MinimumOSVersion raw "$APP/Info.plist" 2>/dev/null || true)
  if [ "$MIN" = "17.0" ]; then
    echo "✓ MinimumOSVersion = $MIN"
  else
    echo "✗ MinimumOSVersion = ${MIN:-未知}（期望 17.0）"
    FAILED=1
  fi
else
  echo "✗ 找不到 Debug 产物"
  FAILED=1
fi

step "Release 编译"
rm -rf "$ROOT/build-release"
if xcodebuild -project TetrisGB.xcodeproj -scheme TetrisGB -destination "$DESTINATION" \
     -configuration Release -derivedDataPath "$ROOT/build-release" build CODE_SIGNING_ALLOWED=NO >"$LOG" 2>&1; then
  echo "✓ Release BUILD SUCCEEDED"
  check_warnings "Release"
else
  echo "✗ Release 编译失败"
  grep -E "error:" "$LOG" | head -20
  FAILED=1
fi

step "签名配置（仅真机部署需要）"
TEAM=$(sed -n 's/.*DEVELOPMENT_TEAM = \([^;]*\);.*/\1/p' TetrisGB.xcodeproj/project.pbxproj | head -1)
echo "DEVELOPMENT_TEAM = ${TEAM:-（空）}"
echo "钥匙串：$(security find-identity -v -p codesigning 2>/dev/null | tail -1)"
echo "提示：真机部署需在 Xcode → Settings → Accounts 登录对应 Apple ID；"
echo "      命令行打真机包还需 -allowProvisioningUpdates（GUI 会自动处理）。"

echo
if [ "$FAILED" -ne 0 ]; then
  echo "自检未全部通过"
  exit 1
fi
echo "全部通过"
