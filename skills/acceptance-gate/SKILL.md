---
name: acceptance-gate
description: 跑完整验收并生成证据包。当需要「判定这个版本能不能交付」时使用。包含 Playwright 越权用例模板、证据包结构与一键命令。
---

# 技能：验收闸门

## 何时用
- 一个任务批次完成，准备交给客户前
- 客户说「有个地方不对」，需要复现并留证
- 每次发版前（无论大小）

## 一键命令
```bash
pwsh scripts/gate.ps1 -Project . -Out acceptance
```
脚本会依次跑 lint → typecheck → unit → e2e → audit，并把输出写进 `acceptance/<日期>-gate.md`。
任一步失败即中止，**不继续跑后续步骤**（避免用后面的绿灯掩盖前面的红灯）。

## 证据包结构
```
acceptance/
  2026-12-20-gate.md          # 汇总：结论、条目通过率、失败明细
  2026-12-20-security.md      # 安全审查报告
  2026-12-20-accept.md        # 逐条对照验收标准
  traces/2026-12-20/          # Playwright trace 与截图
  artifacts/                  # 覆盖率、扫描原始输出
```

汇总文件开头固定一行：
```
结论：不通过 ｜ 条目 12/14 ｜ 高危失败 1 ｜ trace：acceptance/traces/2026-12-20/
```

## Playwright 配置要点
```ts
// playwright.config.ts 关键项
export default defineConfig({
  retries: process.env.CI ? 1 : 0,   // 本地不重试，暴露不稳定用例
  reporter: [['html', { outputFolder: 'acceptance/playwright-report' }],
             ['json', { outputFile: 'acceptance/artifacts/results.json' }]],
  use: {
    trace: 'retain-on-failure',       // 失败才有 trace，节省空间
    video: 'retain-on-failure',
    screenshot: 'only-on-failure',
    baseURL: process.env.E2E_BASE_URL ?? 'http://localhost:3000',
  },
  projects: [{ name: 'chromium', use: devices['Desktop Chrome'] }],
});
```

## 越权用例模板（必写）
```ts
// e2e/security/tenant-isolation.spec.ts
import { test, expect } from '@playwright/test';
import { loginAs, seedTenant } from '../fixtures';

test('租户 A 无法读取租户 B 的资源', async ({ page, request }) => {
  const a = await seedTenant('tenant-a');
  const b = await seedTenant('tenant-b');

  await loginAs(page, a.admin);
  const res = await request.get(`/api/projects/${b.projectId}`, {
    headers: { cookie: await page.context().cookies().then(c => c.map(x => `${x.name}=${x.value}`).join('; ')) },
  });

  // 403 或 404 均可接受；200 一律视为 Critical
  expect([403, 404]).toContain(res.status());
});

test('未登录访问受保护路由被拦截', async ({ page }) => {
  await page.goto('/dashboard');
  await expect(page).toHaveURL(/\/login/);
});
```

## 判定纪律
- `BLOCKED`（环境没起来、数据缺失）**不算通过**。
- 标准有歧义 → 标 `AMBIGUOUS` 退回，不自行裁决。
- 失败一律回 G4 修代码，不回 G1 改规格。
- 不允许删除上一轮 `acceptance/` 报告，只追加。

## 反面模式（看到就停）
- 为了让 e2e 绿而 `test.skip`
- 用 `waitForTimeout` 掩盖竞态
- 断言只查「页面没报错」
- 只用单租户数据跑多租户系统
