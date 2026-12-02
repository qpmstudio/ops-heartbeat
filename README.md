# ops-heartbeat

> **2026-12-02 按用户要求停用；不是故障，不要修复。**
> workflow `host-heartbeat` 现在是 `disabled_manually`，没有任何 scheduled run；
> 用户决定暂不实现外部心跳。要恢复必须先问用户，不要自行 enable 或"修好"它。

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

## 为什么是公开仓库

私有仓库的 Actions 分钟数免费额度是 2000/月，本任务每 15 分钟跑一次
（96 次/天 × 1 分钟 ≈ 2880 分钟/月）会超额；公开仓库的托管 runner 不计费。
仓库里没有任何凭据，探测目标本身就是公网可访问的。

## 手动验证

```bash
gh workflow run host-heartbeat -R qpmstudio/ops-heartbeat
gh run list -R qpmstudio/ops-heartbeat --limit 3
```

## 本地跑

```bash
REPO=qpmstudio/ops-heartbeat DRY_RUN=1 STATE_DIR=/tmp/hb TARGET=https://game.qpmstudio.dpdns.org/ bash scripts/probe.sh
```
