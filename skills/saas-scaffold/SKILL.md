---
name: saas-scaffold
description: 从零起一个可交付的 SaaS 项目的标准动作。当客户要「一个能收钱的系统」时使用。含脚手架选择、四处只许人改的代码、上线清单。
---

# 技能：SaaS 起手

## 第一步：选脚手架，不要自己搭地基
| 情况 | 选择 |
| --- | --- |
| 标准订阅制、要最快能演示 | Supabase 官方 SaaS Starter（Next.js + Auth + Stripe） |
| 多租户卖给企业、计费要扛 webhook 重试 | MakerKit（商业授权） |
| 官网与应用需分离 | Supastarter（商业授权） |
| 预算敏感、能自己补升级 | Open SaaS / Shipkit Bones 免费层 |

```bash
npx create-next-app@latest my-saas --example https://github.com/supabase-community/nextjs-subscription-payments --use-pnpm
```

## 第二步：手写这四件事（禁止交给 agent 从零生成）
1. **多租户模型**：`tenant_id` 上每一张业务表 + 复合索引 `(tenant_id, id)`。
2. **RLS 策略**：`USING` 与 `WITH CHECK` 都要写；先写策略再写接口。
3. **计费 webhook**：验签、幂等键、重试、套餐变更状态机。
4. **鉴权封装**：一个 `requireTenant()` 帮助函数，所有服务端入口都过它。

> 这四处是漏洞高发区，也是「看起来能跑、边界一压就塌」的典型。写完立刻配越权测试。

## 第三步：目录与第一版骨架
```
src/app/(marketing)/        官网
src/app/(app)/              登录后应用
src/app/api/                路由处理器
src/lib/auth.ts             requireTenant / requireRole
src/lib/db.ts               带租户上下文的查询封装
supabase/migrations/        策略与表结构，含 RLS
e2e/                        旅程用例
```

## 第四步：先写三条用例，再写业务
- 注册 → 建租户 → 建第一条数据（happy path）
- 跨租户读 → 403/404
- 未登录访问 → 跳登录

## 第五步：上线清单
- [ ] 环境变量全部来自密钥管理，不在仓库
- [ ] RLS 在**生产库**上生效（本地常忘）
- [ ] Stripe webhook 已配正式 endpoint 与验签密钥
- [ ] 错误上报（Sentry）接入，含 release 版本号
- [ ] 备份与恢复演练过一次
- [ ] 限流：登录、注册、写接口
- [ ] `robots.txt` / 隐私政策 / 条款页（企业客户会查）

## 常见坑
- 本地 SQLite/内存库跑通，生产 Postgres 因 RLS 报错 → 一开始就用真库
- 前端隐藏按钮当权限 → 服务端必须再校验
- `service_role` key 出现在客户端 → 立即轮换
- 只测单租户 → 上线后必然越权
