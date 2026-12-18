---
name: anc-framework
description: 交付 Agent-Native 应用框架/SDK 的标准动作。当交付物是「给别人接的框架」而非一个应用时使用。含公开 API 设计、示例、eval 套件与迁移策略。
---

# 技能：Agent-Native 框架交付

## 与 SaaS 交付的本质区别
SaaS 的验收是「用户旅程跑通」；框架的验收是「**别人按文档写的代码能跑通，且改动不会退化**」。所以框架交付的核心产物不是界面，是**契约 + 示例 + 评测集**。

## 交付物清单（缺一不算交付）
1. **公开 API 的契约测试**：每个导出的函数/类都有测试，且测试只依赖公开 API。
2. **三个示例**：最小可跑、典型业务、边界（多 agent 协作或长流程）。
3. **eval 集 + 基线分数**：能证明「这次改动没有让质量下降」。
4. **文档**：每段代码都能执行；API 参考从类型生成，不手写。
5. **版本与迁移说明**：破坏性变更必须给迁移脚本。
6. **客户能独立复跑**：`pnpm test` / `uv run pytest` 在其机器上通过。

## 技术选型建议
| 交付形态 | 底层 |
| --- | --- |
| TS 框架 / 可嵌入前端的 SDK | Vercel AI SDK（多 provider 统一 API、流式、工具调用）+ Mastra（workflow/memory/Studio） |
| Python 框架 / 数据密集 | Pydantic AI（类型安全、内置 harness）或 LangGraph（状态图、checkpoint、故障恢复） |
| 给非技术客户的可改流程 | Dify / n8n 自托管，但**不作为框架内核** |

抽象层要薄：核心只提供「模型调用 + 工具注册 + 状态持久化 + 可观测」四件事。其余做成可选插件。

## eval 套件最小结构
```
evals/
  datasets/
    golden.jsonl        # 20-50 条，输入 + 期望要点
  scorers/
    contains.ts         # 确定性断言优先
    llm-judge.ts        # 主观项，需写明判据
  run.ts                # 输出分数 + 与基线 diff
  baseline.json         # 上次通过的分数，随版本更新
```
```bash
pnpm eval            # 全量
pnpm eval --diff     # 与 baseline 比对，退化即失败
```

## 可观测要求
- 每次 agent 运行产生 trace，含：模型、耗时、token、工具调用序列、最终输出。
- 敏感字段脱敏；trace 可导出给客户。
- 至少一个「成本看板」维度（按项目 / 按会话）。

## 供应链纪律
- MCP 只挂白名单（见 `mcp/mcp.whitelist.json`），第三方 MCP 先读源码。
- 模型 provider 走适配层，禁止业务代码直接 import 某家 SDK。
- 提示词外置为文件，可版本化、可 A/B。

## 验收判定（与 SaaS 不同）
| 项 | 通过标准 |
| --- | --- |
| 契约 | 公开 API 测试全绿 |
| 示例 | 三个示例在干净环境一次跑通 |
| 质量 | eval 总分不低于 baseline |
| 文档 | 文档中的代码块可执行（用脚本抽取执行） |
| 迁移 | 旧版本示例在新版本下仍能跑或给出迁移脚本 |
