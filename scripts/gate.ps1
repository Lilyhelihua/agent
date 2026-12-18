param(
    [string]$Project = ".",
    [string]$Out = "acceptance"
)

# 一键闸门：lint -> typecheck -> unit -> e2e -> audit
# 任一步失败即中止，不继续（避免后面的绿灯掩盖前面的红灯）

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

$steps = @(
    @{ Name = "lint";      Cmd = "$runScript lint" },
    @{ Name = "typecheck"; Cmd = "$runScript typecheck" },
    @{ Name = "unit";      Cmd = "$runScript test -- --run" },
    @{ Name = "e2e";       Cmd = "$pm exec playwright test" },
    @{ Name = "audit";     Cmd = "$pm audit --audit-level=high" }
)

$results = @()
$aborted = $false

$hasE2E = (Test-Path (Join-Path $Project "playwright.config.ts")) -or
          (Test-Path (Join-Path $Project "playwright.config.js")) -or
          (Test-Path (Join-Path $Project "playwright.config.mjs"))

foreach ($s in $steps) {
    if ($aborted) {
        $results += [pscustomobject]@{ Step = $s.Name; Status = "SKIPPED"; Note = "前序失败，已中止" }
        continue
    }
    if ($s.Name -eq "e2e" -and (-not $hasE2E)) {
        $results += [pscustomobject]@{ Step = $s.Name; Status = "SKIP"; Note = "未接入 Playwright（缺 playwright.config）" }
        continue
    }
    if (($s.Name -eq "lint" -or $s.Name -eq "typecheck" -or $s.Name -eq "unit") -and ($scripts -notcontains $s.Name)) {
        $results += [pscustomobject]@{ Step = $s.Name; Status = "SKIP"; Note = "package.json 无此脚本" }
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

$failed = @($results | Where-Object { $_.Status -eq "FAIL" }).Count
$verdict = "通过"
if ($failed -gt 0) { $verdict = "不通过" }

$md = @()
$md += "# 闸门报告 $stamp"
$md += ""
$md += "结论：**$verdict** ｜ 失败步骤：$failed ｜ 包管理器：$pm"
$md += ""
$md += "| 步骤 | 结果 | 备注 |"
$md += "| --- | --- | --- |"
foreach ($r in $results) { $md += "| $($r.Step) | $($r.Status) | $($r.Note) |" }
$md += ""
$md += "## 下一步"
if ($failed -gt 0) {
    $md += "1. 打开对应 .log 定位根因"
    $md += "2. 交还 builder 修复（禁止改测试求绿）"
    $md += "3. 重跑本脚本，直到全绿"
} else {
    $md += "1. 交 security-reviewer 做 G6"
    $md += "2. 交 acceptance-runner 做 G7"
}
Set-Content -Path $report -Value ($md -join "`n") -Encoding UTF8

Write-Host ""
Write-Host "报告：$report" -ForegroundColor Green
if ($failed -gt 0) { exit 1 } else { exit 0 }
