# SPEC · 项目列表与成员邀请（demo-saas）

> 由 spec-writer 产出。缺任一节视为未完成，构建 agent 有权拒绝开工。
> 上游输入：`docs/ACCEPTANCE.md`（G0，2026-12-19 PO 签字冻结，11 条 AC、11 项决策）。本 SPEC 与其冲突时以 ACCEPTANCE 为准，并走 `docs/CHANGELOG-ACCEPTANCE.md`。
> 冻结后变更同步：C-001（项目名同租户去重）已落入 §2 / §4 / §5 / §6；§7 两项待确认已由 PO 于 2026-12-19 裁定。
> 错误码语义全局固定：**401** 未登录 · **403** 同租户越权 · **404** 不存在（跨租户一律 404，避免探测） · **409** 状态冲突 · **422** 校验失败。

## 1. 范围

**本期做：** 在租户隔离边界内交付项目列表页 `/projects`（每页 20 条、创建时间倒序、名称包含搜索、admin 可新建项目）与一次性邀请链接（admin 签发/撤销，被邀请人接受后成为 member）；登录仅面向验收环境预置账号。

**本期不做：**（与 `docs/ACCEPTANCE.md`「本期不做」逐条一致，已冻结）

1. 注册、自助找回密码、注销等账号生命周期功能 —— 账号由验收环境预置，登录页为唯一入口
2. 邮件 / 短信发送邀请 —— 仅生成可复制链接，触达由邀请人自行完成
3. 项目详情页；项目的重命名、编辑、删除、归档
4. 独立成员管理页：成员列表、移除成员、变更角色、成员主动退出
5. owner 角色与三级角色体系、角色/租户所有权转让
6. 项目级权限与「仅看我参与的项目」可见性模型 —— 可见性粒度 = 租户
7. 批量邀请、邀请二维码
8. 项目数 / 成员数 / 邀请数配额限制，以及任何计费行为（Stripe 待接入）
9. 审计日志、站内信 / 推送等实时通知
10. 多租户成员资格（一个账号加入多个租户）—— 行为层面已明确拒绝：已属于其他租户的账号打开本租户邀请链接返回 404（AC-009 反例 3）

## 2. 数据模型

落地于 Supabase Postgres（AGENTS §2 既定栈，非新选型）；用户主体由 Supabase Auth 的 `auth.users` 管理，本期不建用户表、仅外键引用。预置账号由验收环境种子创建，凭证经环境变量注入（AGENTS §6）。

> **RLS 硬性要求**：`tenant_members`、`projects`、`invitations` 三张业务表必须启用行级安全，策略效果 = 任何会话仅能读写本租户行，跨租户查询结果为空（由接口层统一转 404）。RLS 策略与鉴权封装属 AGENTS §6 禁区，**仅人 + 验收 agent 可落笔，builder 只消费、禁止编写或修改**。

| 表 | 字段 | 类型 | 可空 | 约束 | 说明 |
| --- | --- | --- | --- | --- | --- |
| tenants | id | uuid | 否 | PK | 租户标识 |
| tenants | name | text | 否 | 1–100 字符 | 展示用（邀请接受页「加入租户 A」文案） |
| tenants | created_at | timestamptz | 否 | 默认当前时刻 | |
| tenant_members | id | uuid | 否 | PK | |
| tenant_members | tenant_id | uuid | 否 | FK→tenants | 多租户必填 |
| tenant_members | user_id | uuid | 否 | FK→auth.users，**UNIQUE** | UNIQUE(user_id) 即「单租户成员资格」（决策 #9） |
| tenant_members | role | text | 否 | CHECK ∈ {admin, member} | 经邀请加入者固定 member（决策 #4、AC-009） |
| tenant_members | created_at | timestamptz | 否 | 默认当前时刻 | |
| projects | id | uuid | 否 | PK | |
| projects | tenant_id | uuid | 否 | FK→tenants | 多租户必填 |
| projects | name | text | 否 | trim 后 1–100 字符；UNIQUE(tenant_id, name)（精确匹配、大小写敏感，`[低风险默认，PO 可否决]`） | 存储 trim 后的值；空/纯空白拒绝（AC-004 反例 1）；同租户重名拒绝（AC-004 反例 2，C-001） |
| projects | created_at | timestamptz | 否 | 默认当前时刻 | 列表排序键（决策 #10） |
| invitations | id | uuid | 否 | PK | |
| invitations | tenant_id | uuid | 否 | FK→tenants | 多租户必填 |
| invitations | token | text | 否 | **UNIQUE**，≥128-bit 密码学安全随机 | 链接载体（见 ADR-001）；不得写入日志/异常栈 |
| invitations | created_by | uuid | 否 | FK→auth.users | 签发 admin |
| invitations | status | text | 否 | CHECK ∈ {pending, used, revoked}，默认 pending | expired 不落库，由 expires_at 派生（见 ADR-002） |
| invitations | expires_at | timestamptz | 否 | = 签发时刻 + 7×24h（决策 #6） | |
| invitations | used_by | uuid | 是 | FK→auth.users | 接受成功时写入 |
| invitations | used_at | timestamptz | 是 | | |
| invitations | revoked_by | uuid | 是 | FK→auth.users | |
| invitations | revoked_at | timestamptz | 是 | | |
| invitations | created_at | timestamptz | 否 | 默认当前时刻 | |

**唯一/复合约束与索引（穷举）：**

| 表 | 约束/索引 | 支撑条目 |
| --- | --- | --- |
| tenant_members | UNIQUE(tenant_id, user_id) | AC-009 反例 2（重复加入不新增记录） |
| tenant_members | UNIQUE(user_id) | AC-009 反例 3（单租户资格） |
| tenant_members | INDEX(tenant_id, created_at) | 租户内成员查询 |
| projects | INDEX(tenant_id, created_at DESC, id ASC) | AC-002/006（倒序 + 稳定分页） |
| projects | UNIQUE(tenant_id, name) | AC-004 反例 2（同租户去重，C-001） |
| invitations | UNIQUE(token) | AC-008/009（一次性） |
| invitations | INDEX(tenant_id, created_at) | AC-011（待处理邀请列表） |

## 3. 权限矩阵

> 本表是 `e2e/security/` 越权用例的直接输入，已穷举。角色面（决策 #4）：仅匿名 / 无租户已登录账号 / member / admin。「平台管理员」本期不存在：系统不得提供任何识别入口，若数据中出现该身份一律按匿名处理。「他租户账号」= 对目标资源而言不属于该租户的任何已登录账号（含其 admin，如 `admin-b` 之于租户 A）。页面级未登录一律重定向 `/login`（携回跳目标）；接口级未登录一律 401。

| 资源 / 操作 | 匿名 | 无租户已登录账号 | member（本租户） | admin（本租户） | 他租户账号 | 平台管理员 |
| --- | --- | --- | --- | --- | --- | --- |
| 项目列表 读（页面+接口，含搜索/分页） | 页面→重定向登录；接口→401 | 空态页：空列表 + 提示「等待管理员邀请链接加入租户」（§7 已确认） | 允许，仅本租户 | 允许，仅本租户 | 自己租户的列表允许；带租户 A 标识的请求→404 | 不存在（按匿名） |
| 项目 新建 | 接口 401；无页面入口 | 403（无租户可操作） | 403，且页面无「新建」入口（AC-005） | 允许 | 404（带标识）；无租户 A 上下文入口 | 不存在（按匿名） |
| 邀请 签发 | 401 | 403 | 403，且页面无「邀请成员」入口（AC-005/008 反例） | 允许 | 404 | 不存在（按匿名） |
| 邀请 待处理列表 读 | 401 | 403 | 403 | 允许（仅本租户；响应不含 token 明文） | 404 | 不存在（按匿名） |
| 邀请 撤销（仅 pending 且未过期） | 401 | 403 | 403（AC-011 反例） | 允许；目标已 used/expired/revoked→409 | 404 | 不存在（按匿名） |
| 邀请接受页 `/invites/{token}` 打开 | 重定向登录，登录后回跳（AC-009） | 有效→确认加入页；used/expired/revoked→对应提示页 | 「已是成员」提示页（200，非错误，AC-009 反例 2） | 同 member | **一律 404，不泄露邀请与项目存在性**（AC-009 反例 3） | 不存在（按匿名） |
| 邀请 接受（提交） | 401 | 有效→200 入租户为 member；used→409；expired/revoked/不存在→404 | 409（已是成员，邀请状态不变） | 同 member | 404 | 不存在（按匿名） |
| 任意携带他租户资源标识的直访（项目/邀请，页面+接口） | 接口 401；页面重定向登录 | 404 | 404 | 404 | 404（AC-003） | 不存在（按匿名） |

## 4. 接口契约

| 方法 | 路径 | 入参 | 出参 | 错误码 |
| --- | --- | --- | --- | --- |
| GET | /api/projects | `page`：≥1 整数，默认 1；`q`：可选，trim 后 ≤100 字符 | `{ items: Project[≤20], total, page, pageSize: 20 }`；排序 (created_at DESC, id ASC)；`q` 为名称包含匹配、忽略大小写 | 401；422（page 非法 / q 超长） |
| POST | /api/projects | `{ name }`：trim 后 1–100 字符 | 201 `Project` | 401；403（member）；409（同租户重名，C-001）；422（名称空/超长） |
| POST | /api/invitations | —（租户取自会话） | 201 `{ id, url: "/invites/{token}", expires_at }` | 401；403（member） |
| GET | /api/invitations | `status=pending`（本期唯一支持值） | `{ items: [{ id, status, created_at, expires_at }] }`，**不含 token** | 401；403（member）；422（status 非法） |
| POST | /api/invitations/{id}/revoke | — | 200 `{ id, status: "revoked" }` | 401；403（member）；404（他租户/不存在）；409（已 used/expired/revoked） |
| POST | /api/invitations/{token}/accept | — | 200 `{ tenant_id, role: "member" }` | 401；404（不存在/expired/revoked/他租户账号）；409（已 used / 已是该租户成员） |
| GET | /invites/{token}（页面） | — | 见权限矩阵「邀请接受页」行 | 页面级 404 / 重定向登录 |
| — | 登录 | Supabase Auth 标准端点，预置账号凭证 | 会话 | 由 Auth 承担；本期不自定义认证接口（AC-001 反例：错误凭证不创建会话） |

## 5. 状态与边界

**邀请状态机：**

```
              ┌─ 接受成功 ────→ used（终态，落库）
pending ──────┼─ admin 撤销 ──→ revoked（终态，落库）
              └─ expires_at 已过 → expired（终态，派生：status 仍为 pending）
```

- 三个终态互不迁移；expired 判定以服务器 UTC 时刻为准（存派生取舍见 ADR-002）。
- 终态上的操作：revoke→409；accept（used）→409；accept（expired/revoked）→404（对外与「不存在」不可区分，防状态探测）。

**边界与并发（穷举）：**

- 分页：pageSize 固定 20，接口不接受 pageSize 参数（防绕过 AC-006 断言）；`page` 超出总页数 → 200 + 空 items + 真实 total。
- 名称：项目名 trim 后 1–100 字符（存储值即 trim 后值）；同租户内去重 UNIQUE(tenant_id, name)，精确匹配、大小写敏感（`[低风险默认，PO 可否决]`），冲突 → 409（C-001）。
- 搜索：`q` 按字面量包含匹配，通配符（`%`、`_` 等）无特殊含义、不得注入；trim 后空串 = 不过滤；匹配忽略大小写（AC-007）。
- 排序稳定性：created_at 相同时以 id ASC 次序排序，保证翻页并集无重无漏（AC-006）。
- token：≥128-bit 密码学安全随机、UNIQUE；仅经 URL 传输；不得出现在日志、异常栈、GET /api/invitations 响应中。
- 并发/幂等：accept 必须原子完成 pending→used 迁移，同一邀请并发接受仅一个 200、其余 409；重复 accept、重复 revoke 幂等返回 409 且无副作用；接受成功后 UNIQUE(user_id) 兜底单租户资格。
- 邀请数量：每租户 pending 邀请可多条并存、无上限（配额在「本期不做」#8）；各条生命周期独立。
- 会话：`/api/*`（除 Auth 登录端点）无有效会话一律 401；`/projects`、`/invites/*` 未登录重定向 `/login` 并携带回跳目标（AC-001/009）。
- 时间夹具：过期类验收允许种子数据直写过去时刻或 mock 时钟（ACCEPTANCE「验收环境预置」），判定标准不变。

## 6. 验收映射

| 验收条目 | 实现点（规划路径，App Router） |
| --- | --- |
| AC-001 登录 | `app/login/page.tsx` + Supabase Auth 会话 + `app/projects/page.tsx` |
| AC-002 列表可见性 | `app/projects/page.tsx` + `GET /api/projects` + `projects` 表（RLS + 复合索引） |
| AC-003 跨租户 404 | RLS 策略（禁区角色落笔）+ 全部携带标识接口的 404 分支（§4）+ `e2e/security/tenant-isolation.spec.ts` |
| AC-004 新建项目 | `app/projects/page.tsx`「新建」入口 + `POST /api/projects` + `projects` 表（UNIQUE(tenant_id, name)） |
| AC-005 member 越权 403 | 页面入口按 role 条件渲染 + `POST /api/projects`、`POST /api/invitations` 的 403 分支 |
| AC-006 分页 | `GET /api/projects?page` + 分页控件 + 稳定排序 (created_at DESC, id ASC) |
| AC-007 搜索 | `GET /api/projects?q` + 搜索框（字面量包含匹配） |
| AC-008 签发邀请 | 「邀请成员」入口 + `POST /api/invitations` + `invitations` 表（token、expires_at=+7d） |
| AC-009 接受加入 | `app/invites/[token]/page.tsx` + `POST /api/invitations/{token}/accept` + `tenant_members`（UNIQUE(user_id)、UNIQUE(tenant_id,user_id)） |
| AC-010 7 天过期 | `expires_at` 派生 expired 判定 + 状态提示页 / 404 分支（§3、§5） |
| AC-011 撤销 | 邀请入口内待处理列表 + `GET /api/invitations` + `POST /api/invitations/{id}/revoke` + `revoked_at` |

## 7. 待确认

- [x] 无租户账号直接访问 `/projects` 的页面行为：**空态页 + 提示「等待管理员邀请链接加入租户」**（PO 2026-12-19 确认；权限矩阵第 1 行已同步；不新增 AC 条目）。
- [x] 项目名重名：**同租户内去重**（PO 2026-12-19 确认；因新增 AC 反例，已走 `docs/CHANGELOG-ACCEPTANCE.md` C-001，AC-004 增补反例 2）。
- [ ] `[低风险默认，PO 可否决]` 去重口径为精确匹配（大小写敏感）；如需大小写不敏感去重，涉及断言变化需另开 C-002。

## ADR 提示（G2 输入；本 SPEC 不做选型）

| # | 议题 | 需要裁定的点 |
| --- | --- | --- |
| ADR-001 | 邀请 token 载体与存储 | 不透明随机串（库中明文或摘要）vs 签名 JWT；影响撤销即时性、每请求查库成本、泄露面 |
| ADR-002 | expired 状态派生 vs 落库 | 本 SPEC 暂按「读时派生」（status 仅 pending/used/revoked）；备选：定时任务落库 expired，影响 CHECK 取值与撤销竞态 |

> 另注（非选型）：RLS 策略、鉴权封装、middleware、计费 webhook 属 AGENTS §6 禁区，仅人 + 验收 agent 可改；builder 开工前须按 AGENTS 附录读取 `node_modules/next/dist/docs/` 对应指南（Next.js 16 约定与旧版存在破坏性差异）。
