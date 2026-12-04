#!/bin/bash
# 引擎逻辑自检：不需要 Xcode 工程，直接编译 Engine 目录下的纯 Swift 文件
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
OUT="$(mktemp -d)/tetris_engine_tests"
xcrun swiftc -D DEBUG -O \
  "$ROOT/TetrisGB/Engine/Tetromino.swift" \
  "$ROOT/TetrisGB/Engine/GBRules.swift" \
  "$ROOT/TetrisGB/Engine/TetrisEngine.swift" \
  "$ROOT/Tests/EngineTests/main.swift" \
  -o "$OUT"
"$OUT"
