#!/usr/bin/env bash
# 外部心跳探针：连续 2 次失败才开 issue；恢复后评论并关闭。
# 环境变量：TARGET / REPO / ASSIGNEE / STATE_DIR / TIMEOUT / DRY_RUN
set -uo pipefail

TARGET="${TARGET:-https://game.qpmstudio.dpdns.org/}"
REPO="${REPO:?需要 REPO=owner/name}"
ASSIGNEE="${ASSIGNEE:-DevenWen}"
STATE_DIR="${STATE_DIR:-state}"
TIMEOUT="${TIMEOUT:-10}"
DRY_RUN="${DRY_RUN:-0}"
LABEL="heartbeat"

mkdir -p "$STATE_DIR"
ST="$STATE_DIR/state.json"

fails=0; first_fail=""; issue=""
if [ -f "$ST" ]; then
  fails=$(jq -r '.fails // 0' "$ST" 2>/dev/null || echo 0)
  first_fail=$(jq -r '.first_fail // ""' "$ST" 2>/dev/null || echo "")
  issue=$(jq -r '.issue // ""' "$ST" 2>/dev/null || echo "")
fi

code=$(curl -sS -o /dev/null -w '%{http_code}' -m "$TIMEOUT" "$TARGET" 2>/dev/null) || true
[ -z "${code:-}" ] && code="000"
now=$(date -u +%Y-%m-%dT%H:%M:%SZ)

ok=0
case "$code" in 2*|3*) ok=1 ;; esac

echo "probe target=$TARGET code=$code ok=$ok fails=$fails issue=${issue:-none}"

save_state() {
  jq -n --argjson f "$fails" --arg ff "$first_fail" --arg i "$issue" \
    '{fails:$f, first_fail:$ff, issue:$i}' > "$ST"
}

duration() {
  python3 - "$1" "$2" <<'PY'
import sys, datetime
a = datetime.datetime.strptime(sys.argv[1], '%Y-%m-%dT%H:%M:%SZ')
b = datetime.datetime.strptime(sys.argv[2], '%Y-%m-%dT%H:%M:%SZ')
m = max(0, int((b - a).total_seconds() // 60))
print(f"{m//60} 小时 {m%60} 分钟" if m >= 60 else f"{m} 分钟")
PY
}

issue_state() {
  gh api "repos/$REPO/issues/$1" --jq .state 2>/dev/null || echo missing
}

if [ "$ok" = 1 ]; then
  if [ -n "$issue" ]; then
    dur=$(duration "$first_fail" "$now")
    st=$(issue_state "$issue")
    if [ "$st" = "open" ]; then
      if [ "$DRY_RUN" = "1" ]; then
        echo "[dry] 会评论并关闭 issue #$issue，持续 $dur"
      else
        gh api -X POST "repos/$REPO/issues/$issue/comments" \
          -f body="已恢复：$TARGET 在 $now 返回 $code。本次故障持续 $dur（首次失败 $first_fail）。" >/dev/null
        gh api -X PATCH "repos/$REPO/issues/$issue" -f state=closed >/dev/null
        echo "已评论并关闭 issue #$issue，持续 $dur"
      fi
    elif [ -n "$issue" ]; then
      echo "issue #$issue 状态为 $st，跳过恢复评论"
    fi
  fi
  fails=0; first_fail=""; issue=""
  save_state
  exit 0
fi

fails=$((fails + 1))
[ -z "$first_fail" ] && first_fail="$now"

if [ "$fails" -lt 2 ]; then
  echo "首次失败，不报警（需连续 2 次）"
  save_state
  exit 0
fi

if [ -n "$issue" ]; then
  if [ "$(issue_state "$issue")" = "open" ]; then
    echo "已存在开着的问题 #$issue，不重复报警"
    save_state
    exit 0
  fi
  issue=""
fi

body=$(printf '自动心跳探测连续 %s 次失败。\n\n- 目标：%s\n- 最后一次状态码：%s（超时 %ss 记 000）\n- 首次失败：%s\n- 判定：HTTP 5xx / 连接失败 / 超时\n\n主机可能已停机或隧道中断。恢复后本 issue 会被自动评论并关闭。' \
  "$fails" "$TARGET" "$code" "$TIMEOUT" "$first_fail")

if [ "$DRY_RUN" = "1" ]; then
  echo "[dry] 会开 issue 并 assign $ASSIGNEE"
  save_state
  exit 0
fi

num=$(gh api -X POST "repos/$REPO/issues" \
  -f title="[心跳] $TARGET 探测失败（$now）" \
  -f body="$body" \
  -f "assignees[]=$ASSIGNEE" \
  -f "labels[]=$LABEL" --jq .number)
issue="$num"
echo "已开 issue #$issue 并 assign $ASSIGNEE"
save_state
