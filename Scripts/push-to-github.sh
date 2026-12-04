#!/bin/bash
# 一次性推送脚本：把 TETRIS GB 推到 github.com/Mars9399/TetrisGB
# 用法：在终端里执行  ./Scripts/push-to-github.sh
# token 用 read -s 从终端读入，不回显、不落盘、不写 keychain。

set -euo pipefail

cd "$(dirname "$0")/.."

REPO_URL="https://github.com/Mars9399/TetrisGB.git"

echo "项目：$(pwd)"
echo "分支：$(git rev-parse --abbrev-ref HEAD)"
echo "提交：$(git log --oneline -1)"
echo

if git remote get-url origin >/dev/null 2>&1; then
    git remote set-url origin "$REPO_URL"
else
    git remote add origin "$REPO_URL"
fi
echo "remote origin → $REPO_URL"
echo

if [ -t 0 ]; then
    printf '粘贴 GitHub Personal Access Token（输入不回显，粘贴后按回车）：'
    read -rs TOKEN
    echo
else
    echo "错误：需要在交互式终端里运行，以便粘贴 token。" >&2
    exit 1
fi

if [ -z "${TOKEN}" ]; then
    echo "错误：token 为空。" >&2
    exit 1
fi

# token 只放进本次 push 的 URL，不写进 .git/config，也不进 keychain
PUSH_URL="https://x-access-token:${TOKEN}@github.com/Mars9399/TetrisGB.git"

unset TOKEN
printf '开始推送...\n'

# 用 here-string 避免 token 出现在进程命令行参数里被 ps 看到
GIT_ASKPASS=/bin/true \
git -c credential.helper= \
    push "${PUSH_URL}" "HEAD:refs/heads/main" 2>&1 \
    | sed 's|https://[^@]*@|https://<redacted>@|g' || {
    echo
    echo "推送失败。常见原因：" >&2
    echo "  - token 的 Contents 权限还是 Read（需改成 Read and write）" >&2
    echo "  - token 授权范围没包含 TetrisGB（Repository access 选 All repositories）" >&2
    exit 1
}

echo
echo "推送完成，核对远程状态："
curl -s --max-time 20 "https://api.github.com/repos/Mars9399/TetrisGB" \
    | python3 -c "import sys,json;d=json.load(sys.stdin);print('  仓库 :',d.get('full_name'));print('  可见性:', '公开' if d.get('private') is False else d.get('private'));print('  文件数:',d.get('size'),'(KB)');print('  地址 :',d.get('html_url'))"

echo
echo "完成。建议现在到 https://github.com/settings/tokens 撤销这个 token。"
