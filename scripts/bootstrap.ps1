param(
    [Parameter(Mandatory = $true)][string]$Target,
    [switch]$Git
)

# 把 agent team 配置装进一个已有或新建的仓库
# 用法：powershell -File scripts\bootstrap.ps1 -Target D:\work\demo-saas -Git

$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$pack = Split-Path $PSScriptRoot -Parent
if (-not (Test-Path (Join-Path $pack "AGENTS.md"))) {
    Write-Host "找不到配置源目录，请在 agent-team-pack 内运行本脚本" -ForegroundColor Red
    exit 1
}

if (-not (Test-Path $Target)) {
    New-Item -ItemType Directory -Path $Target -Force | Out-Null
    Write-Host "创建目录：$Target" -ForegroundColor Cyan
}
$Target = (Resolve-Path $Target).Path

# --- 只建空目录，pack 里已有的目录交给复制 ---
$dirs = @("docs", "docs\adr", "docs\templates", "acceptance", "acceptance\traces",
          "tests", "e2e", "evals")
foreach ($d in $dirs) {
    $p = Join-Path $Target $d
    if (-not (Test-Path $p)) { New-Item -ItemType Directory -Path $p -Force | Out-Null }
}

# --- 复制（已存在则另存 .pack，不覆盖你的改动） ---
function Copy-PackItem($rel) {
    $src = Join-Path $pack $rel
    $dst = Join-Path $Target $rel
    if (-not (Test-Path $src)) { return }
    if (Test-Path $dst) {
        Copy-Item $src "$dst.pack" -Recurse -Force
        Write-Host "已存在，另存为 $rel.pack（需手工合并）" -ForegroundColor Yellow
    } else {
        $parent = Split-Path $dst -Parent
        if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        Copy-Item $src $dst -Recurse -Force
        Write-Host "写入 $rel" -ForegroundColor Green
    }
}

Copy-PackItem "AGENTS.md"
Copy-PackItem "CLAUDE.md"
Copy-PackItem "agents"
Copy-PackItem "skills"
Copy-PackItem "workflows"
Copy-PackItem "mcp"
Copy-PackItem "scripts\gate.ps1"
Copy-PackItem "scripts\bootstrap.ps1"

foreach ($t in @("SPEC.md", "ACCEPTANCE.md", "ADR.md")) {
    $srcT = Join-Path $pack "templates\$t"
    $dstT = Join-Path $Target "docs\templates\$t"
    if ((Test-Path $srcT) -and -not (Test-Path $dstT)) {
        Copy-Item $srcT $dstT -Force
        Write-Host "写入 docs\templates\$t" -ForegroundColor Green
    }
}

# --- .gitignore ---
$gi = Join-Path $Target ".gitignore"
$lines = @()
if (Test-Path $gi) { $lines = @(Get-Content $gi) }
$need = @("node_modules/", ".env", ".env.*", "acceptance/traces/", "acceptance/*.log",
          "acceptance/playwright-report/", "test-results/", "!.env.example")
foreach ($n in $need) { if ($lines -notcontains $n) { $lines += $n } }
Set-Content -Path $gi -Value ($lines -join "`n") -Encoding UTF8

# --- git ---
if ($Git) {
    Push-Location $Target
    if (-not (Test-Path (Join-Path $Target ".git"))) {
        git init | Out-Null
        git add -A | Out-Null
        git commit -m "chore: init agent team config" | Out-Null
        Write-Host "git 仓库已初始化并提交" -ForegroundColor Green
    } else {
        Write-Host "已是 git 仓库，跳过 init" -ForegroundColor Yellow
    }
    Pop-Location
}

Write-Host ""
Write-Host "=== 下一步 ===" -ForegroundColor Cyan
Write-Host "1. 改 AGENTS.md 的【技术栈】与【常用命令】为这个项目的真实命令"
Write-Host "2. 对 agent 说：按 agents/intake-analyst.md 把需求写成 docs/ACCEPTANCE.md"
Write-Host "3. 跑闸门：powershell -File scripts/gate.ps1 -Project . -Out acceptance"
Write-Host ""
Write-Host "目标目录：$Target"
