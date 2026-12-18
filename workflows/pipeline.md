# 交付流水线（八道闸门）

> 每道闸门都有产物与通过标准。没过不许进下一道。G7 失败回 G4，不回 G1。

```
G0 受理 ── G1 规格 ── G2 方案 ── G3 任务 ── G4 构建 ── G5 测试 ── G6 安全 ── G7 验收 ── 交付
                                                   ↑                              │
                                                   └──────── 不通过回退 ────────────┘
```

| 闸门 | 执行者 | 输入 | 产物 | 通过标准 | 常见失败 |
| --- | --- | --- | --- | --- | --- |
| G0 | intake-analyst + 你 | 客户原话 | `docs/ACCEPTANCE.md` | 每条可机器判定，含反例 | 写成「希望好用」 |
| G1 | spec-writer | ACCEPTANCE | `docs/SPEC.md` | 六节齐全，权限矩阵穷举 | 权限矩阵写「按惯例」 |
| G2 | architect | SPEC | `docs/adr/*.md` | 至少一条被否决方案 | 没识别不可逆决策 |
| G3 | planner | SPEC + ADR | `docs/TASKS.md` | 每任务 ≤ 半天且有验证命令 | 任务映射不到验收条目 |
| G4 | builder | 单个任务 | 提交 | lint + typecheck 绿，最小 diff | 顺手重构、留 TODO |
| G5 | test-author | ACCEPTANCE | `tests/` `e2e/` + 报告 | 每条标准有映射，含三类负向用例 | 只测 happy path |
| G6 | security-reviewer | 代码 | `acceptance/*-security.md` | 越权用例通过，无高危 | 只跑扫描不看逻辑 |
| G7 | acceptance-runner | 全部 | `acceptance/*-accept.md` | 逐条 PASS，附 trace | 把 BLOCKED 当通过 |

## 角色权限矩阵（谁可以动什么）

| 角色 | src/ | tests/ | e2e/ | docs/ACCEPTANCE | middleware / RLS / 计费 |
| --- | --- | --- | --- | --- | --- |
| builder | 写 | 禁 | 禁 | 禁 | 禁 |
| test-author | 读 | 写 | 写 | 禁 | 读 |
| security-reviewer | 读 | 读 | 读 | 读 | 读 |
| acceptance-runner | 读 | 读 | 读 | 读 | 读 |
| 你（PO） | 写 | 写 | 写 | 写 | 写 |

## 并行策略
- 不相干任务 → 各自 `git worktree`，独立分支，独立验收
- 会碰同一批文件 → 串行
- 一个分支上永远只有一个 builder 在写

```bash
git worktree add ../wt-t007 -b t007
# 在 wt-t007 里交给 builder，做完后在主仓 accept 再 merge
git worktree remove ../wt-t007
```

## 每次交付必附
1. `docs/ACCEPTANCE.md`（冻结版）
2. `acceptance/<日期>-gate.md`
3. `acceptance/<日期>-security.md`
4. `acceptance/<日期>-accept.md`
5. Playwright trace 压缩包
6. 依赖锁定文件（`pnpm-lock.yaml` / `uv.lock`）
