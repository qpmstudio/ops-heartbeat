# ops-heartbeat

> **2026-12-02 按用户要求停用；不是故障，不要修复。**
> workflow `host-heartbeat` 现在是 `disabled_manually`，没有任何 scheduled run；
> 用户决定暂不实现外部心跳。要恢复必须先问用户，不要自行 enable 或"修好"它。
> 停用原因、实验证据与代价见下方「停用记录」与「schedule 在该账户下不触发」。

从 **GitHub 托管的 runner**（不在被监控的主机上）每 15 分钟探测一次
`https://game.qpmstudio.dpdns.org/`，用来发现主机硬停机这类"没有告警的死亡"。

## 判定

| 探测结果 | 判定 |
|---|---|
| HTTP 2xx / 3xx | 成功 |
| HTTP 5xx、连接失败、10 秒超时 | 失败（超时记 `000`） |

## 报警规则

- **连续 2 次失败**才开 issue（单次抖动不报），issue 自动 assign `DevenWen`，走 GitHub 邮件通知。
- 恢复后自动在该 issue 下评论「已恢复」并附故障持续时间，然后关闭。
- 失败计数保存在 Actions cache（`hb-state-*`），缓存过期会从 0 重新计数——最坏情况是延迟一轮报警。

## schedule 在该账户下不触发（2026-12-01 实验结论）

**结论**：`qpmstudio` 这个账户下，GitHub Actions 的 `schedule` 事件不触发。
新建仓库与有历史的老仓库都一样；手动 `workflow_dispatch` 和 `push` 触发正常。
这是账户/平台级现象，不是本仓库的 YAML、权限或分支配置问题——改 workflow 不会修好它。

### 证据一：本仓库全生命周期的 run 事件类型

- workflow：`.github/workflows/heartbeat.yml`（id `437058842`），cron `2,17,32,47 * * * *`。
- 首次提交 `74e4b41`（2026-12-01T14:03:28Z）上 `main`，停用时间 2026-12-02T01:27:52Z，
  存活约 11 小时 24 分，按 cron 应触发 **约 45 次**。
- 实际：全部 run 共 **5 次，事件类型全是 `workflow_dispatch`，`schedule` 事件 0 次**
  （2026-12-01T14:03:39Z、14:04:17Z、14:04:51Z、14:05:30Z、14:08:44Z，均 success）。
- `/actions/runs?event=schedule` 查该仓库：`total_count = 0`。

### 证据二：仓库内 5 分钟探针（同一仓库，换更密的 cron）

- `6520940`（2026-12-01T15:16:52Z）临时加 `.github/workflows/cron-canary.yml`，cron `*/5 * * * *`；
  `7725a41`（2026-12-01T16:14:15Z）删除，commit 原文「移除 cron 探针（验证完毕）」。
- 存活约 57 分钟，按 `*/5` 应触发约 11 次；该 workflow 只有 `schedule` + `workflow_dispatch`、
  没有 `push` 触发，因此它的 run 历史是干净信号：**0 次 run**。

### 证据三：老仓库对照（排除"新仓库调度未注册"）

- `qpmstudio/sre_demo`：2026-07-15 创建，**非 fork**，默认分支 `main`，有 7 月—8 月的 9 次
  `push`（`dev` 分支）成功/失败记录，说明该仓库的 Actions 本身是通的。
- `53d20fb`（2026-12-01T15:50:25Z）在 `main` 上加 `.github/workflows/cron-canary.yml`，
  cron `*/5 * * * *`，同样只有 `schedule` + `workflow_dispatch`；
  `684d84b`（2026-12-01T16:14:11Z）删除，commit 原文「移除 cron 探针（验证完毕：schedule 不触发）」。
- 存活 23 分 46 秒，`*/5` 应落在 15:55 / 16:00 / 16:05 / 16:10 四个槽位，实际 **0 次 run**。
- 注意：该仓库同一时段的两次 push 也没有产生任何 run，因为仅剩的 `deploy.yml` 只监听
  `push: branches: [dev]`，与 schedule 无关——不要把它误读成"push 也不触发"。

### 已排除的原因

- 组织级 `GET /orgs/qpmstudio/actions/permissions`：`enabled_repositories=all`、`allowed_actions=all`；
- 仓库级 `GET /repos/qpmstudio/ops-heartbeat/actions/permissions`：`enabled=true`、`allowed_actions=all`、
  `sha_pinning_required=false`；仓库 `archived=false`、`disabled=false`、默认分支 `main`；
- workflow 在默认分支上、`state=active`、cron 语法有效（手动触发 5 次全部成功）；
- `githubstatus.com` 在排查时（2026-12-02T01:20Z）显示 All Systems Operational——平台状态页全绿不算证据，
  以上是实际事件类型对账；
- 不能用 `qpmstudio/zitadel` 当对照：它是 fork 且历史 0 次 run。

## 停用记录

- **时间**：2026-12-02T01:27:52Z，`gh workflow disable 437058842`，状态 `disabled_manually`。
- **原因**：**用户于 2026-12-02 明确要求「先不要实现这个心跳机制了」**。不是故障、
  不是 GitHub 侧报错、不是额度问题，**不要修复、不要 enable、不要"顺手验证一下"**。
- 仓库保留、历史保留，方便日后恢复时复用探测与报警逻辑。

### 停用后的代价（务必知情）

- **外部告警为零。** 主机硬停（断电、整机离线）没有任何自动通知，只能靠人发现。
- 最近一次整机停机是约 36 小时后、因为「有人要用这台机器」才被发现的。
- 本机侧仍在的：systemd 看门狗（冻结 30 秒复位）、kdump、每日巡检——
  它们救得了"卡死"，**救不了断电和整机消失**。不要把"本机监控还在"当成"有告警"。

### 恢复时的两条路

1. **Cloudflare Worker Cron**：在 CF 免费额度内每 5 分钟探测，失败开 GitHub issue。
   需要给现有 API token 加 `Workers Scripts: Edit` + `Workers KV Storage: Edit`，
   另需一个只对 `qpmstudio/ops-heartbeat` 有 Issues 读写权限的细粒度 PAT。
2. **UptimeRobot 免费监控**：加一条 HTTP 监控（`https://game.qpmstudio.dpdns.org/`，5 分钟一次，
   掉线发邮件），零代码零密钥。

恢复前先问用户。

## 为什么是公开仓库

私有仓库的 Actions 分钟数免费额度是 2000/月，本任务每 15 分钟跑一次
（96 次/天 × 1 分钟 ≈ 2880 分钟/月）会超额；公开仓库的托管 runner 不计费。
仓库里没有任何凭据，探测目标本身就是公网可访问的。

## 手动验证（恢复后使用）

```bash
gh workflow run host-heartbeat -R qpmstudio/ops-heartbeat
gh run list -R qpmstudio/ops-heartbeat --limit 3 --json event,createdAt
```

看 `event` 字段：只有 `workflow_dispatch` 出现、没有 `schedule`，就说明调度仍未生效。
