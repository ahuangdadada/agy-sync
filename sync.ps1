param(
    [Parameter(Position = 0)]
    [ValidateSet("init", "status", "push", "pull", "help")]
    [string]$Command = "help",

    [Parameter(Position = 1, ValueFromRemainingArguments = $true)]
    [string[]]$Rest
)

$ErrorActionPreference = "Stop"

$RepoDir     = Split-Path -Parent $MyInvocation.MyCommand.Path
$GeminiDir   = Join-Path $env:USERPROFILE ".gemini"
$ConfigDir   = Join-Path $GeminiDir "config"
$LegacyDir   = Join-Path $GeminiDir "antigravity"

$RootStore   = Join-Path $RepoDir "root"
$ConfigStore = Join-Path $RepoDir "config"
$LegacyStore = Join-Path $RepoDir "legacy"

function Write-Info($msg) { Write-Host "[INFO] $msg" -ForegroundColor Cyan }
function Write-Ok($msg)   { Write-Host "[OK]   $msg" -ForegroundColor Green }
function Write-Warn($msg) { Write-Host "[WARN] $msg" -ForegroundColor Yellow }

function Invoke-Git {
    param(
        [string[]]$GitArgs,
        [switch]$Quiet,
        [switch]$AllowFailure
    )
    $prev = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        if ($Quiet) {
            & git @GitArgs 2>&1 | Out-Null
        } else {
            & git @GitArgs 2>&1 | ForEach-Object { Write-Host "$_" }
        }
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prev
    }
    if (-not $AllowFailure -and $code -ne 0) {
        throw "git $($GitArgs -join ' ') 执行失败 (退出码: $code)"
    }
    return $code
}

function Ensure-Dirs {
    New-Item -ItemType Directory -Force -Path $RootStore, (Join-Path $ConfigStore "rules"), (Join-Path $ConfigStore "skills"), (Join-Path $ConfigStore "plugins") | Out-Null
}

function Sync-File($src, $dst, $removeIfMissing) {
    if (Test-Path -LiteralPath $src -PathType Leaf) {
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst) | Out-Null
        Copy-Item -LiteralPath $src -Destination $dst -Force
        Write-Info "同步文件: $src -> $dst"
    } elseif ($removeIfMissing -and (Test-Path -LiteralPath $dst -PathType Leaf)) {
        Remove-Item -LiteralPath $dst -Force
        Write-Warn "本地已删除，同步移除: $dst"
    }
}

function Sync-Dir($src, $dst, $label) {
    if (Test-Path -LiteralPath $src -PathType Container) {
        $items = Get-ChildItem -LiteralPath $src -Force | Where-Object { $_.Name -ne ".gitkeep" -and $_.Name -ne ".DS_Store" }
        if ($items.Count -gt 0) {
            New-Item -ItemType Directory -Force -Path $dst | Out-Null
            # 清理目标目录中不再存在的项（保留 .gitkeep）
            Get-ChildItem -LiteralPath $dst -Force | Where-Object { $_.Name -ne ".gitkeep" } | Remove-Item -Recurse -Force
            foreach ($item in $items) {
                Copy-Item -LiteralPath $item.FullName -Destination (Join-Path $dst $item.Name) -Recurse -Force
            }
            Write-Info "同步目录 ($label): $src -> $dst"
        }
    }
}

function Backup-Local {
    $ts = Get-Date -Format "yyyyMMdd-HHmmss"
    $backupDir = Join-Path $GeminiDir ".sync-backup-$ts"
    $targets = @(
        (Join-Path $GeminiDir "GEMINI.md"),
        (Join-Path $GeminiDir "AGENTS.md"),
        (Join-Path $ConfigDir "GEMINI.md"),
        (Join-Path $ConfigDir "AGENTS.md"),
        (Join-Path $ConfigDir "rules"),
        (Join-Path $ConfigDir "skills"),
        (Join-Path $ConfigDir "plugins")
    )
    $exists = $targets | Where-Object { Test-Path -LiteralPath $_ }
    if ($exists.Count -eq 0) { return }

    New-Item -ItemType Directory -Force -Path (Join-Path $backupDir "root"), (Join-Path $backupDir "config") | Out-Null
    foreach ($f in @("GEMINI.md", "AGENTS.md")) {
        $p1 = Join-Path $GeminiDir $f
        if (Test-Path -LiteralPath $p1) { Copy-Item $p1 (Join-Path $backupDir "root\$f") -Force }
        $p2 = Join-Path $ConfigDir $f
        if (Test-Path -LiteralPath $p2) { Copy-Item $p2 (Join-Path $backupDir "config\$f") -Force }
    }
    foreach ($d in @("rules", "skills", "plugins")) {
        $dp = Join-Path $ConfigDir $d
        if (Test-Path -LiteralPath $dp) { Copy-Item $dp (Join-Path $backupDir "config\$d") -Recurse -Force }
    }
    Write-Ok "已自动备份当前本地规则、技能和插件到: $backupDir"
}

function Collect-FromLocal {
    Ensure-Dirs
    Sync-File (Join-Path $GeminiDir "GEMINI.md") (Join-Path $RootStore "GEMINI.md") $true
    Sync-File (Join-Path $GeminiDir "AGENTS.md") (Join-Path $RootStore "AGENTS.md") $true
    Sync-File (Join-Path $ConfigDir "GEMINI.md") (Join-Path $ConfigStore "GEMINI.md") $true
    Sync-File (Join-Path $ConfigDir "AGENTS.md") (Join-Path $ConfigStore "AGENTS.md") $true
    Sync-Dir  (Join-Path $ConfigDir "rules")     (Join-Path $ConfigStore "rules")   "全局规则"
    Sync-Dir  (Join-Path $ConfigDir "skills")    (Join-Path $ConfigStore "skills")  "全局技能"
    Sync-Dir  (Join-Path $ConfigDir "plugins")   (Join-Path $ConfigStore "plugins") "全局插件"

    if (Test-Path -LiteralPath (Join-Path $LegacyDir "skills")) {
        Sync-Dir (Join-Path $LegacyDir "skills") (Join-Path $LegacyStore "skills") "旧版全局技能"
    }
    if (Test-Path -LiteralPath (Join-Path $LegacyDir "global_workflows")) {
        Sync-Dir (Join-Path $LegacyDir "global_workflows") (Join-Path $LegacyStore "global_workflows") "旧版全局工作流"
    }
}

function Apply-ToLocal {
    New-Item -ItemType Directory -Force -Path $GeminiDir, $ConfigDir | Out-Null
    Sync-File (Join-Path $RootStore "GEMINI.md")   (Join-Path $GeminiDir "GEMINI.md") $false
    Sync-File (Join-Path $RootStore "AGENTS.md")   (Join-Path $GeminiDir "AGENTS.md") $false
    Sync-File (Join-Path $ConfigStore "GEMINI.md") (Join-Path $ConfigDir "GEMINI.md") $false
    Sync-File (Join-Path $ConfigStore "AGENTS.md") (Join-Path $ConfigDir "AGENTS.md") $false
    Sync-Dir  (Join-Path $ConfigStore "rules")     (Join-Path $ConfigDir "rules")   "全局规则"
    Sync-Dir  (Join-Path $ConfigStore "skills")    (Join-Path $ConfigDir "skills")  "全局技能"
    Sync-Dir  (Join-Path $ConfigStore "plugins")   (Join-Path $ConfigDir "plugins") "全局插件"

    if (Test-Path -LiteralPath (Join-Path $LegacyStore "skills")) {
        Sync-Dir (Join-Path $LegacyStore "skills") (Join-Path $LegacyDir "skills") "旧版全局技能"
    }
    if (Test-Path -LiteralPath (Join-Path $LegacyStore "global_workflows")) {
        Sync-Dir (Join-Path $LegacyStore "global_workflows") (Join-Path $LegacyDir "global_workflows") "旧版全局工作流"
    }
}

Push-Location $RepoDir
try {
    switch ($Command) {
        "init" {
            if (-not $Rest -or -not $Rest[0]) {
                Write-Error "用法: .\sync.ps1 init <私有Git仓库URL>"
            }
            $url = $Rest[0]
            if (-not (Test-Path -LiteralPath (Join-Path $RepoDir ".git"))) {
                Invoke-Git -GitArgs @("init", "-b", "main") | Out-Null
            }
            if ((Invoke-Git -GitArgs @("rev-parse", "--verify", "HEAD") -Quiet -AllowFailure) -ne 0) {
                Invoke-Git -GitArgs @("add", "-A") | Out-Null
                Invoke-Git -GitArgs @("commit", "-m", "init: Antigravity rules & skills sync toolkit") | Out-Null
            }
            if ((Invoke-Git -GitArgs @("remote", "get-url", "origin") -Quiet -AllowFailure) -eq 0) {
                Invoke-Git -GitArgs @("remote", "set-url", "origin", $url) | Out-Null
            } else {
                Invoke-Git -GitArgs @("remote", "add", "origin", $url) | Out-Null
            }
            Invoke-Git -GitArgs @("push", "-u", "origin", "main") | Out-Null
            Write-Ok "已绑定远程仓库并推送完成: $url"
        }
        "status" {
            Write-Info "=== 本机 Antigravity 全局规则与技能 ==="
            $found = $false
            foreach ($f in @((Join-Path $GeminiDir "GEMINI.md"), (Join-Path $GeminiDir "AGENTS.md"), (Join-Path $ConfigDir "GEMINI.md"), (Join-Path $ConfigDir "AGENTS.md"))) {
                if (Test-Path -LiteralPath $f) { Write-Host "  [规则文件] $f"; $found = $true }
            }
            if (Test-Path -LiteralPath (Join-Path $ConfigDir "rules")) {
                Get-ChildItem (Join-Path $ConfigDir "rules") -File -Recurse | ForEach-Object { Write-Host "  [规则] $($_.FullName)"; $found = $true }
            }
            if (Test-Path -LiteralPath (Join-Path $ConfigDir "skills")) {
                Get-ChildItem (Join-Path $ConfigDir "skills") -Filter "SKILL.md" -Recurse | ForEach-Object { Write-Host "  [技能] $($_.FullName)"; $found = $true }
            }
            if (Test-Path -LiteralPath (Join-Path $ConfigDir "plugins")) {
                Get-ChildItem (Join-Path $ConfigDir "plugins") -Directory | ForEach-Object { Write-Host "  [插件] $($_.FullName)"; $found = $true }
            }
            if (-not $found) { Write-Host "  (当前本机暂无自定义全局规则或技能)" }
            Write-Host ""
            Write-Info "=== 同步仓库 Git 状态 ==="
            Invoke-Git -GitArgs @("status", "--short") | Out-Null
        }
        "push" {
            $msg = if ($Rest) { ($Rest -join " ") } else { "sync rules, skills & plugins from $env:COMPUTERNAME ($(Get-Date -Format 'yyyy-MM-dd HH:mm'))" }
            $hasRemote = ((Invoke-Git -GitArgs @("remote", "get-url", "origin") -Quiet -AllowFailure) -eq 0)
            if ($hasRemote) {
                $pullCode = Invoke-Git -GitArgs @("pull", "--rebase", "origin", "main") -Quiet -AllowFailure
                if ($pullCode -ne 0) {
                    Write-Warn "拉取远程更新跳过或暂无远程分支，继续收集并推送"
                }
            }
            Collect-FromLocal
            Invoke-Git -GitArgs @("add", "-A") | Out-Null
            if ((Invoke-Git -GitArgs @("diff", "--cached", "--quiet") -Quiet -AllowFailure) -eq 0) {
                Write-Ok "本地规则、技能和插件没有新变化，无需提交。"
                break
            }
            Invoke-Git -GitArgs @("status", "--short") | Out-Null
            Invoke-Git -GitArgs @("commit", "-m", $msg) | Out-Null
            if ($hasRemote) {
                Invoke-Git -GitArgs @("push", "-u", "origin", "main") | Out-Null
                Write-Ok "已成功推送到远程仓库！"
            } else {
                Write-Warn "已提交到本地，尚未绑定远程仓库。请运行: .\sync.ps1 init <私有Git仓库URL>"
            }
        }
        "pull" {
            Invoke-Git -GitArgs @("pull", "--rebase", "origin", "main") | Out-Null
            Backup-Local
            Apply-ToLocal
            Write-Ok "同步完成！重启或新开对话即可生效。"
        }
        default {
            Write-Host @"
Antigravity 全局规则与技能同步脚本 (Windows PowerShell)

用法:
  .\sync.ps1 status               查看本机已有的全局规则/技能及仓库状态
  .\sync.ps1 init <Git仓库URL>    绑定私有 Git 仓库并推送框架
  .\sync.ps1 push [提交说明]      将本机的规则和技能收集并推送到远程仓库
  .\sync.ps1 pull                 从远程仓库拉取并同步到本机（同步前自动备份）
"@
        }
    }
} finally {
    Pop-Location
}
