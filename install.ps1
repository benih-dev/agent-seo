# Agent SEO Installer for Windows
#
# Installs the Agent Skills suite for any harness that reads SKILL.md folders:
#   agents (default)  ~\.agents\skills   Codex, Devin, Gemini CLI, OpenCode, generic
#   codex | devin | gemini | opencode     aliases of "agents"
#   claude            ~\.claude\skills   (+ ~\.claude\agents for the specialist agents)
#   cursor            ~\.cursor\skills
#
# Usage:
#   .\install.ps1                              # ~\.agents\skills
#   .\install.ps1 -Harness claude,codex        # copy once, link into the others
#   .\install.ps1 -Dir .\.agents\skills        # project-local install
#   .\install.ps1 -Source C:\src\agent-seo     # install from a checkout
param(
    [string]$Harness = $(if ($env:AGENT_SEO_HARNESS) { $env:AGENT_SEO_HARNESS } else { 'agents' }),
    [string]$Dir = $env:AGENT_SEO_SKILLS_DIR,
    [string]$Source = $env:AGENT_SEO_SOURCE
)

$ErrorActionPreference = "Stop"

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "|   Agent SEO - Installer             |" -ForegroundColor Cyan
Write-Host "|   Agent Skills SEO suite             |" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# Supported range. scripts/runtime.py (MIN_PYTHON, MAX_PYTHON) is the source
# of truth; tests/test_python_range.py keeps this copy in step.
$MinMinor = 11
$MaxMinor = 14
$script:SeenPython = @()

function Resolve-Python {
    # An override must be supported; it is never silently replaced.
    if ($env:AGENT_SEO_PYTHON) {
        return Test-PythonCandidate -Exe $env:AGENT_SEO_PYTHON -Args @()
    }

    # The default interpreter first, so an existing runtime keeps its Python.
    # 'py -3' means the newest installed, which can be one we do not support yet.
    $candidates = @(
        @{ Exe = 'py'; Args = @('-3') },
        @{ Exe = 'python3'; Args = @() },
        @{ Exe = 'python'; Args = @() }
    )
    for ($minor = $MaxMinor; $minor -ge $MinMinor; $minor--) {
        $candidates += @{ Exe = 'py'; Args = @("-3.$minor") }
        $candidates += @{ Exe = "python3.$minor"; Args = @() }
    }

    foreach ($candidate in $candidates) {
        $resolved = Test-PythonCandidate -Exe $candidate.Exe -Args $candidate.Args
        if ($null -ne $resolved) {
            return $resolved
        }
    }

    return $null
}

function Invoke-External {
    param(
        [Parameter(Mandatory = $true)][string]$Exe,
        [Parameter(Mandatory = $true)][string[]]$Args,
        [switch]$Quiet
    )

    $previousErrorActionPreference = $ErrorActionPreference
    $hasNativePreference = $null -ne (Get-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue)
    if ($hasNativePreference) {
        $previousNativePreference = $PSNativeCommandUseErrorActionPreference
    }

    try {
        $ErrorActionPreference = 'Continue'
        if ($hasNativePreference) {
            $PSNativeCommandUseErrorActionPreference = $false
        }

        $output = & $Exe @Args 2>&1 | ForEach-Object { $_.ToString() }
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousErrorActionPreference
        if ($hasNativePreference) {
            $PSNativeCommandUseErrorActionPreference = $previousNativePreference
        }
    }

    if (-not $Quiet -and $null -ne $output -and $output.Count -gt 0) {
        $output | ForEach-Object { Write-Host $_ }
    }

    return @{ ExitCode = $exitCode; Output = $output }
}

function Test-PythonCandidate {
    param(
        [Parameter(Mandatory = $true)][string]$Exe,
        [string[]]$Args = @()
    )

    $pythonCmd = Get-Command -Name $Exe -ErrorAction SilentlyContinue
    if ($null -eq $pythonCmd) {
        return $null
    }

    $probeCode = "import sys; print(sys.executable); print(sys.version.split()[0]); raise SystemExit(0 if (3, $MinMinor) <= sys.version_info[:2] <= (3, $MaxMinor) else 1)"
    $probe = Invoke-External -Exe $Exe -Args @($Args + @('-c', $probeCode)) -Quiet
    $probeText = ($probe.Output -join "`n")

    if ($probeText -match 'Microsoft Store|WindowsApps|App execution alias|was not found') {
        return $null
    }

    if ($probe.ExitCode -ne 0) {
        if ($probe.ExitCode -eq 1 -and $probe.Output.Count -ge 2 -and "$($probe.Output[1])" -match '^\d+\.\d+') {
            $script:SeenPython += "$($probe.Output[1]) ($(@($Exe) + $Args -join ' '))"
        }
        return $null
    }

    return @{ Exe = $Exe; Args = $Args }
}

# Check prerequisites
$python = Resolve-Python
if ($null -eq $python) {
    $found = 'no Python'
    if ($script:SeenPython.Count -gt 0) { $found = $script:SeenPython -join ', ' }
    if ($env:AGENT_SEO_PYTHON) {
        Write-Host "[x] AGENT_SEO_PYTHON must be Python 3.$MinMinor to 3.$MaxMinor. Found: $found." -ForegroundColor Red
    } else {
        Write-Host "[x] Agent SEO needs Python 3.$MinMinor to 3.$MaxMinor. Found: $found. Install Python 3.$MaxMinor from python.org or set AGENT_SEO_PYTHON." -ForegroundColor Red
    }
    exit 1
}

try {
    $pythonVersion = & $python.Exe @($python.Args + @('--version')) 2>&1
    Write-Host "[+] $pythonVersion detected" -ForegroundColor Green
} catch {
    Write-Host "[x] Python is installed but could not be executed." -ForegroundColor Red
    exit 1
}

try {
    git --version | Out-Null
    Write-Host "[+] Git detected" -ForegroundColor Green
} catch {
    Write-Host "[x] Git is required but not installed." -ForegroundColor Red
    exit 1
}

# Harness roots. Keep in step with install.sh and scripts/agent_harness.py.
function Get-HarnessRoot([string]$Name) {
    switch ($Name.Trim().ToLower()) {
        { @('agents','generic','codex','devin','gemini','opencode') -contains $_ } { return (Join-Path $env:USERPROFILE '.agents\skills') }
        { @('claude','claude-code') -contains $_ } { return (Join-Path $env:USERPROFILE '.claude\skills') }
        'cursor' { return (Join-Path $env:USERPROFILE '.cursor\skills') }
        default { throw "Unknown harness: $Name (use agents, codex, devin, gemini, opencode, claude, cursor)" }
    }
}

$HarnessList = @($Harness -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
if ($HarnessList.Count -eq 0) { $HarnessList = @('agents') }
$HarnessRoots = @($HarnessList | ForEach-Object { Get-HarnessRoot $_ })
if ($Dir) {
    $SkillsRoot = [System.IO.Path]::GetFullPath($Dir)
} else {
    $SkillsRoot = $HarnessRoots[0]
}
$ExtraRoots = @($HarnessRoots | Where-Object { $_ -ne $SkillsRoot } | Select-Object -Unique)
$WantsClaude = @($HarnessList | Where-Object { @('claude','claude-code') -contains $_.ToLower() }).Count -gt 0

$SkillDir = Join-Path $SkillsRoot 'seo'
$AgentDir = Join-Path $SkillDir 'agents'
$RepoUrl = "https://github.com/benih-dev/agent-seo"
# Pin to a specific release tag to prevent silent updates from main.
# This default MUST be bumped on every release. CI guard
# (tests/test_manifest_consistency.py) enforces this matches agent-seo.json.
# Override: $env:AGENT_SEO_TAG = 'main'; .\install.ps1
$RepoTag = if ($env:AGENT_SEO_TAG) { $env:AGENT_SEO_TAG } else { 'v2.7.1' }

# Create directories
New-Item -ItemType Directory -Force -Path $SkillDir | Out-Null
New-Item -ItemType Directory -Force -Path $AgentDir | Out-Null

$TempDir = Join-Path $env:TEMP "agent-seo-install"
$keepTemp = ($env:AGENT_SEO_KEEP_TEMP -eq '1')
$usesTemp = -not $Source

try {
    if ($Source) {
        $SrcDir = (Resolve-Path $Source).Path
        if (-not (Test-Path (Join-Path $SrcDir 'skills\seo\SKILL.md'))) {
            throw "$SrcDir is not an agent-seo checkout (skills\seo\SKILL.md missing)."
        }
        Write-Host ">> Installing from $SrcDir..." -ForegroundColor Yellow
    } else {
        if (Test-Path $TempDir) {
            Remove-Item -Recurse -Force $TempDir
        }
        Write-Host ">> Downloading Agent SEO ($RepoTag)..." -ForegroundColor Yellow
        $clone = Invoke-External -Exe 'git' -Args @('clone','-c','core.autocrlf=false','--depth','1','--branch',$RepoTag,$RepoUrl,$TempDir) -Quiet
        if ($clone.ExitCode -ne 0) {
            throw "git clone failed. Output:`n$($clone.Output -join "`n")"
        }
        $SrcDir = $TempDir
    }

    Write-Host "=> Installing skills into $SkillsRoot..." -ForegroundColor Yellow
    $SkillsPath = Join-Path $SrcDir 'skills'
    $installedSkills = @()
    Get-ChildItem -Directory $SkillsPath | ForEach-Object {
        $target = Join-Path $SkillsRoot $_.Name
        New-Item -ItemType Directory -Force -Path $target | Out-Null
        Copy-Item -Recurse -Force (Join-Path $_.FullName '*') $target
        $installedSkills += $target
    }

    # Shared payload lives beside the orchestrator skill.
    foreach ($payload in @('schema', 'data', 'pdf', 'scripts', 'hooks')) {
        $from = Join-Path $SrcDir $payload
        if (Test-Path $from) {
            $to = Join-Path $SkillDir $payload
            New-Item -ItemType Directory -Force -Path $to | Out-Null
            Copy-Item -Recurse -Force (Join-Path $from '*') $to
        }
    }

    Write-Host "=> Installing specialist agent briefs..." -ForegroundColor Yellow
    $AgentsPath = Join-Path $SrcDir 'agents'
    if (Test-Path $AgentsPath) {
        Copy-Item -Force (Join-Path $AgentsPath '*.md') $AgentDir -ErrorAction SilentlyContinue
    }

    $ExtensionsPath = Join-Path $SrcDir 'extensions'
    if (Test-Path $ExtensionsPath) {
        Write-Host "=> Installing extension skills (credentials are set up per extension)..." -ForegroundColor Yellow
        Get-ChildItem -Directory $ExtensionsPath | ForEach-Object {
            $extName = $_.Name
            $extDir = $_.FullName
            $extSkills = Join-Path $extDir 'skills'
            if (Test-Path $extSkills) {
                Get-ChildItem -Directory $extSkills | ForEach-Object {
                    $target = Join-Path $SkillsRoot $_.Name
                    New-Item -ItemType Directory -Force -Path $target | Out-Null
                    Copy-Item -Recurse -Force (Join-Path $_.FullName '*') $target
                    if ($installedSkills -notcontains $target) { $installedSkills += $target }
                }
            }
            $extAgents = Join-Path $extDir 'agents'
            if (Test-Path $extAgents) {
                Copy-Item -Force (Join-Path $extAgents '*.md') $AgentDir -ErrorAction SilentlyContinue
            }
            foreach ($part in @('references', 'scripts')) {
                $from = Join-Path $extDir $part
                if (Test-Path $from) {
                    $to = Join-Path $SkillDir "extensions\$extName\$part"
                    New-Item -ItemType Directory -Force -Path $to | Out-Null
                    Copy-Item -Recurse -Force (Join-Path $from '*') $to
                }
            }
        }
    }

    $reqFile = Join-Path $SrcDir 'requirements.txt'
    $installedReqFile = Join-Path $SkillDir 'requirements.txt'
    if (Test-Path $reqFile) {
        Copy-Item -Force $reqFile $installedReqFile
    }
    $manifest = Join-Path $SrcDir 'agent-seo.json'
    if (Test-Path $manifest) {
        Copy-Item -Force $manifest (Join-Path $SkillDir 'runtime-manifest.json')
    }

    # Instructions name the canonical $HOME/.agents/skills/ root. Rewrite it in
    # the installed Markdown to the absolute skills root (forward slashes work
    # in every Windows shell an agent uses). A second pass is a no-op.
    $canonical = '$HOME/.agents/skills/'
    $absolute = ($SkillsRoot -replace '\\', '/').TrimEnd('/') + '/'
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $installedDocs = @()
    foreach ($root in $installedSkills) {
        $installedDocs += Get-ChildItem -Path $root -Recurse -File -Filter '*.md' -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -notlike '*\.venv\*' }
    }
    $hooksJson = Get-Item -Path (Join-Path $SkillDir 'hooks/hooks.json') -ErrorAction SilentlyContinue
    if ($hooksJson) { $installedDocs += $hooksJson }
    $installedDocs | Select-Object -Unique | ForEach-Object {
        $text = [System.IO.File]::ReadAllText($_.FullName)
        $updated = $text.Replace($canonical, $absolute)
        if ($updated -ne $text) {
            [System.IO.File]::WriteAllText($_.FullName, $updated, $utf8NoBom)
        }
    }

    # Other harness roots get directory junctions (no admin rights needed),
    # falling back to a copy.
    foreach ($root in $ExtraRoots) {
        Write-Host "=> Linking skills into $root..." -ForegroundColor Yellow
        New-Item -ItemType Directory -Force -Path $root | Out-Null
        foreach ($installed in $installedSkills) {
            $dest = Join-Path $root (Split-Path -Leaf $installed)
            if (Test-Path $dest) { Remove-Item -Recurse -Force $dest }
            try {
                New-Item -ItemType Junction -Path $dest -Target $installed | Out-Null
            } catch {
                Copy-Item -Recurse -Force $installed $dest
            }
        }
    }
    if ($WantsClaude) {
        $ClaudeAgents = Join-Path $env:USERPROFILE '.claude\agents'
        Write-Host "=> Copying specialist agents into $ClaudeAgents..." -ForegroundColor Yellow
        New-Item -ItemType Directory -Force -Path $ClaudeAgents | Out-Null
        Copy-Item -Force (Join-Path $AgentDir 'seo-*.md') $ClaudeAgents -ErrorAction SilentlyContinue
    }

    # Use the same standard-library runtime on Windows. It creates an isolated
    # .venv with Scripts\python.exe and installs Chromium through that interpreter.
    Write-Host "=> Creating isolated Python runtime..." -ForegroundColor Yellow
    $runtimeScript = Join-Path $SkillDir 'scripts\runtime.py'
    $runtime = Invoke-External -Exe $python.Exe -Args @($python.Args + @($runtimeScript,'setup'))
    if ($runtime.ExitCode -ne 0 -and $runtime.ExitCode -ne 10) {
        throw "Core Python runtime setup failed. Installation is incomplete."
    }
    if ($runtime.ExitCode -eq 10) {
        Write-Host "  [!] Core runtime installed, but Chromium setup is incomplete." -ForegroundColor Yellow
    }
} catch {
    Write-Host ""
    Write-Host "[x] Installation failed: $($_.Exception.Message)" -ForegroundColor Red
    if ($usesTemp -and $keepTemp -and (Test-Path $TempDir)) {
        Write-Host "Temp dir kept at: $TempDir" -ForegroundColor Yellow
    }
    throw
} finally {
    if ($usesTemp -and -not $keepTemp -and (Test-Path $TempDir)) {
        Remove-Item -Recurse -Force $TempDir
    }
}

Write-Host ""
Write-Host "[+] Agent SEO installed into $SkillsRoot" -ForegroundColor Green
Write-Host ""
Write-Host "Usage:" -ForegroundColor Cyan
Write-Host "  Open your agent (Codex, Devin, Claude Code, Cursor, Gemini CLI, ...) and ask for"
Write-Host "  the skill, e.g. `"seo audit https://example.com`" (slash-command harnesses: /seo audit ...)."
Write-Host ""
Write-Host "Python deps location: $installedReqFile" -ForegroundColor Gray
Write-Host "To uninstall: .\uninstall.ps1 -Dir `"$SkillsRoot`"" -ForegroundColor Gray
