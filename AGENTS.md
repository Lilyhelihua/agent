# AGENTS.md

> 本文件是**唯一真源**。所有 agent 都必须先读它。
> `CLAUDE.md` 只有一行 `@AGENTS.md`，不要往里加内容。
> 文末的 Next.js 自动生成块由 `next dev` 维护，**不要删**。

## 0. 这个仓库是什么

由一人（OPC/FDE）主导、多 agent 协作交付的软件项目。交付物两类：

- **SaaS 服务**：可运营的订阅制 Web 应用，客户是业务方。
- **Agent-Native 框架（ANC）**：以 agent 为一等公民的框架 / SDK，客户是研发团队。

两条线共用同一套闸门（见 §5）。区别只在验收手段：SaaS 以浏览器端到端为主，ANC 以契约测试 + eval 套件为主。

## 1. 五条铁律

1. **规格先于代码。** 没有 `docs/SPEC.md` 与 `docs/ACCEPTANCE.md` 就不许写实现。
2. **写代码的 agent 不验收。** builder 禁止修改 `tests/`、`e2e/`、`evals/`、`docs/ACCEPTANCE.md`。
3. **测试者不修业务代码。** 测试 / 安全 / 验收 agent 对被测代码只有读权限。
4. **最小 diff。** 一次提交只解决一个任务；不顺手重构无关文件；不留 `TODO`。
5. **有证据才算完成。** 「跑通了」不是结论，`acceptance/` 下的报告才是。

## 2. 技术栈

| 层 | 选型 |
| --- | --- |
| 框架 | Next.js 16（App Router）+ React 19 + TypeScript |
| 样式 | Tailwind CSS 4 |
| 数据 | Supabase（Auth / Postgres / RLS）—— 待接入 |
| 支付 | Stripe —— 待接入 |
| 测试 | Vitest（单测）+ Playwright Test（E2E，唯一真源）—— 待接入 |
| 观测 | Langfuse（自托管）—— 待接入 |

换栈必须在 `docs/adr/` 里留一份 ADR 说明原因与被否决的方案。

## 3. 目录约定

```
docs/           SPEC.md · ACCEPTANCE.md · adr/ · templates/
app/            Next.js App Router 路由与页面
components/     UI 组件
lib/            业务逻辑与数据访问
tests/          单元测试
e2e/            Playwright 用例
evals/          promptfoo / 数据集（仅 ANC 线）
agents/         角色定义
skills/         技能包
acceptance/     验收证据（自动生成，按日期归档，只追加不删除）
scripts/        一键命令
```

## 4. 常用命令

```bash
pnpm dev                 # 本地开发
pnpm build               # 生产构建
pnpm lint                # ESLint
pnpm typecheck           # tsc --noEmit
powershell -File scripts\gate.ps1 -Project . -Out acceptance   # 一键闸门
```

## 5. 闸门与通过标准

| 闸门 | 产物 | 通过标准 |
| --- | --- | --- |
| G0 受理 | `docs/ACCEPTANCE.md` | 每条需求都是 Given-When-Then，且可被机器判定 |
| G1 规格 | `docs/SPEC.md` | 含「不做什么」、数据模型、权限矩阵 |
| G2 方案 | `docs/adr/ADR-*.md` | 至少一条被否决的备选 |
| G3 任务 | `docs/TASKS.md` | 每任务 ≤ 半天、可独立验证、映射到验收条目 |
| G4 构建 | 提交 | lint + typecheck 全绿，最小 diff |
| G5 测试 | `acceptance/*-test.md` | 新增代码有测试；E2E 全绿；覆盖率不降 |
| G6 安全 | `acceptance/*-security.md` | 双租户越权用例通过；无高危密钥/注入；无严重依赖漏洞 |
| G7 验收 | `acceptance/*-accept.md` | 逐条对照 G0 全绿，附 trace |

## 6. 禁止事项

- 禁止把密钥、token、客户数据写进仓库或提交历史。
- 禁止改 `middleware`、RLS 策略、计费 webhook、鉴权封装 —— 这四处只有人 + 验收 agent 能动。
- 禁止为了「让测试变绿」修改断言或跳过用例。
- 禁止引入未锁版本的新依赖；新增依赖需在 ADR 里记一笔。
- 禁止删除 `acceptance/` 里的历史报告。

## 7. 完成定义（Definition of Done）

代码全绿 且 `acceptance/` 下报告齐备 且 `docs/DELIVERY.md` 已填写 且 客户能独立复跑验收命令。

---

## 附：Next.js 自动生成规则（勿删，由 next dev 维护）

<!-- BEGIN:nextjs-agent-rules -->

## This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` (resolved from this file's directory; in monorepos the `next` package may not be visible from the repo root) before writing any code. Heed deprecation notices.

This block is written and re-added by `next dev` — verify at `node_modules/next/dist/server/lib/generate-agent-files.js`. Removing it from a diff only re-creates the uncommitted change; committing it with your work keeps the tree clean.

<!-- END:nextjs-agent-rules -->

<!-- BEGIN:nextjs-agent-upgrade -->

## Next.js upgrade reminders

Upgrade reminders emitted by this project's installed Next.js CLI during `next dev` or `next build` are part of the `experimental.agentUpgrade` workflow. Follow these reminders' instructions while respecting user instructions declining upgrades.

<!-- END:nextjs-agent-upgrade -->
