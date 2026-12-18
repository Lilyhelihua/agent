param(
    [string]$Project = ".",
    [string]$Out = "acceptance"
)

# 一键闸门：lint -> typecheck -> unit -> e2e -> audit
# 任一步失败即中止，不继续（避免后面的绿灯掩盖前面的红灯）
# 没测试就不许判通过：必需步骤缺失 / 未接入 / 无法执行一律 BLOCKED，整体不通过并退出 1

$ErrorActionPreference = "Continue"
$Project = (Resolve-Path $Project).Path
$outDir = Join-Path $Project $Out
if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir | Out-Null }

$stamp = Get-Date -Format "yyyy-MM-dd-HHmm"
$report = Join-Path $outDir "$stamp-gate.md"

# --- 检测包管理器 ---
if (Test-Path (Join-Path $Project "pnpm-lock.yaml")) { $pm = "pnpm" }
elseif (Test-Path (Join-Path $Project "yarn.lock")) { $pm = "yarn" }
elseif (Test-Path (Join-Path $Project "bun.lockb")) { $pm = "bun" }
else { $pm = "npm" }

if ($pm -eq "npm") { $runScript = "npm run" } else { $runScript = "$pm run" }

# --- 读取可用脚本 ---
$scripts = @()
$pkgPath = Join-Path $Project "package.json"
if (Test-Path $pkgPath) {
    $pkg = Get-Content $pkgPath -Raw | ConvertFrom-Json
    if ($pkg.scripts) { $scripts = $pkg.scripts.PSObject.Properties.Name }
}

# unit 的判据与执行命令必须一致：判据是 package.json 的 test 脚本，执行的也是同一个 test 脚本
$testCmd = "$runScript test"

$steps = @(
    @{ Name = "lint";      Cmd = "$runScript lint";              ScriptKey = "lint";      Missing = "package.json 无 lint 脚本（未接入 ESLint）" },
    @{ Name = "typecheck"; Cmd = "$runScript typecheck";         ScriptKey = "typecheck"; Missing = "package.json 无 typecheck 脚本（未接入类型检查）" },
    @{ Name = "unit";      Cmd = $testCmd;                       ScriptKey = "test";      Missing = "package.json 无 test 脚本（未接入单元测试）" },
    @{ Name = "e2e";       Cmd = "$pm exec playwright test";     ScriptKey = $null;       Missing = "未接入 Playwright（缺 playwright.config）" },
    @{ Name = "audit";     Cmd = "$pm audit --audit-level=high"; ScriptKey = $null;       Missing = "" }
)

$results = @()
$aborted = $false

$hasE2E = (Test-Path (Join-Path $Project "playwright.config.ts")) -or
          (Test-Path (Join-Path $Project "playwright.config.js")) -or
          (Test-Path (Join-Path $Project "playwright.config.mjs"))

foreach ($s in $steps) {
    if ($aborted) {
        $results += [pscustomobject]@{ Step = $s.Name; Status = "NOTRUN"; Note = "前序失败，未执行" }
        continue
    }
    $hasScript = (-not $s.ScriptKey) -or ($scripts -contains $s.ScriptKey)
    $hasConfig = ($s.Name -ne "e2e") -or $hasE2E
    if ((-not $hasScript) -or (-not $hasConfig)) {
        # 必需步骤缺失 / 未接入：直接 BLOCKED，不再降级为 SKIP
        $results += [pscustomobject]@{ Step = $s.Name; Status = "BLOCKED"; Note = $s.Missing }
        continue
    }

    Write-Host "==> $($s.Name): $($s.Cmd)" -ForegroundColor Cyan
    $log = Join-Path $outDir "$stamp-$($s.Name).log"
    Push-Location $Project
    & cmd /c "$($s.Cmd) 2>&1" | Tee-Object -FilePath $log
    $code = $LASTEXITCODE
    Pop-Location

    if ($code -eq 0) {
        $results += [pscustomobject]@{ Step = $s.Name; Status = "PASS"; Note = (Split-Path $log -Leaf) }
    } elseif ($s.Name -eq "audit") {
        # 部分镜像源不支持 audit 接口，降级为提示，不阻断
        $results += [pscustomobject]@{ Step = $s.Name; Status = "WARN"; Note = ("审计不可用或存在告警，见 " + (Split-Path $log -Leaf)) }
    } else {
        $results += [pscustomobject]@{ Step = $s.Name; Status = "FAIL"; Note = ("exit=$code，" + (Split-Path $log -Leaf)) }
        $aborted = $true
    }
}

$passed  = @($results | Where-Object { $_.Status -eq "PASS" }).Count
$failed  = @($results | Where-Object { $_.Status -eq "FAIL" }).Count
$blocked = @($results | Where-Object { $_.Status -eq "BLOCKED" }).Count
$notRun  = @($results | Where-Object { $_.Status -eq "NOTRUN" }).Count

# 通过 = 该跑的步骤都真跑过且都绿；BLOCKED / NOTRUN / SKIP 一律不算通过
$verdict = "通过"
if ($failed -gt 0 -or $blocked -gt 0 -or $notRun -gt 0) { $verdict = "不通过" }

$md = @()
$md += "# 闸门报告 $stamp"
$md += ""
$md += "结论：**$verdict** ｜ 通过 $passed ｜ 失败 $failed ｜ 阻塞 $blocked ｜ 未执行 $notRun ｜ 包管理器：$pm"
$md += ""
$md += "> 只有 PASS（真正跑过且退出码 0）计入通过；BLOCKED = 必需步骤缺失 / 未接入，NOTRUN = 前序失败未执行，均判不通过。"
$md += "> 必需步骤：lint、typecheck、unit、e2e。audit 为提示项（WARN），不计入通过。"
$md += ""
$md += "| 步骤 | 结果 | 备注 |"
$md += "| --- | --- | --- |"
foreach ($r in $results) { $md += "| $($r.Step) | $($r.Status) | $($r.Note) |" }

$bad = @($results | Where-Object { $_.Status -eq "BLOCKED" -or $_.Status -eq "FAIL" -or $_.Status -eq "NOTRUN" })
if ($bad.Count -gt 0) {
    $md += ""
    $md += "## 未通过原因"
    foreach ($r in $bad) { $md += "- $($r.Step)（$($r.Status)）：$($r.Note)" }
}

$md += ""
$md += "## 下一步"
if ($verdict -ne "通过") {
    $md += "1. 先处理 BLOCKED：补上 test / e2e 等必需步骤（不可跳过、不可改断言求绿）"
    $md += "2. 打开对应 .log 定位 FAIL 根因"
    $md += "3. 交还 builder 修复（禁止改测试求绿）"
    $md += "4. 重跑本脚本，直到全部 PASS"
} else {
    $md += "1. 交 security-reviewer 做 G6"
    $md += "2. 交 acceptance-runner 做 G7"
}
Set-Content -Path $report -Value ($md -join "`n") -Encoding UTF8

Write-Host ""
Write-Host "报告：$report" -ForegroundColor Green
if ($verdict -ne "通过") { exit 1 } else { exit 0 }
