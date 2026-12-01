#!/usr/bin/env bash
# GitHub 对 public 仓有「60 天无活动自动禁用 scheduled workflow」的规则，
# 而「定时运行」本身不算活动。这里每隔 30 天以上提交一次 heartbeat.txt，
# 用一次真实 push 保住调度。
set -euo pipefail

FILE="heartbeat.txt"
TODAY=$(date -u +%Y-%m-%d)
INTERVAL_DAYS="${INTERVAL_DAYS:-30}"

last=$(grep -oE 'last-keepalive: [0-9]{4}-[0-9]{2}-[0-9]{2}' "$FILE" 2>/dev/null | awk '{print $2}' || true)
[ -z "$last" ] && last="1970-01-01"

age=$(( ( $(date -u -d "$TODAY" +%s) - $(date -u -d "$last" +%s) ) / 86400 ))
echo "keepalive: last=$last today=$TODAY age=${age}d 阈值=${INTERVAL_DAYS}d"

if [ "$age" -lt "$INTERVAL_DAYS" ]; then
  echo "未到保活周期，跳过"
  exit 0
fi

{
  echo "last-keepalive: $TODAY"
  echo "# 这个文件只用于保活。GitHub 会在 public 仓 60 天无活动后禁用 scheduled workflow，"
  echo "# 而定时运行不算活动；因此每 30 天以上由 workflow 自己提交一次。"
} > "$FILE"

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git add "$FILE"
git commit -q -m "chore: keepalive $TODAY（保活 scheduled workflow）"
git push -q
echo "已提交并推送保活：$TODAY"
