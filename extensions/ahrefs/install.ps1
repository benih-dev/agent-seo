# Agent SEO - Ahrefs extension installer (Windows / PowerShell).
# Mirrors extensions/ahrefs/install.sh.
[CmdletBinding()]
param([string]$Harness = '')

$ErrorActionPreference = "Stop"
# Harness locations. Keep in step with scripts/agent_harness.py.
$Harness = if ($Harness) { $Harness } elseif ($env:AGENT_SEO_HARNESS) { $env:AGENT_SEO_HARNESS } else { 'agents' }
$Harness = $Harness.Trim().ToLower()
if ($Harness -eq 'claude-code') { $Harness = 'claude' }
if (@('agents','devin','generic','opencode','codex','gemini','claude','cursor') -notcontains $Harness) {
    throw "Unknown harness: $Harness (use agents, codex, devin, gemini, opencode, claude, cursor)"
}
$SkillsRoot = if ($env:AGENT_SEO_SKILLS_DIR) { $env:AGENT_SEO_SKILLS_DIR } elseif ($Harness -eq 'claude') { Join-Path $HOME '.claude/skills' } elseif ($Harness -eq 'cursor') { Join-Path $HOME '.cursor/skills' } else { Join-Path $HOME '.agents/skills' }
$SkillsRootFwd = ($SkillsRoot -replace '\\', '/').TrimEnd('/') + '/'
$ProfileRoot = if ($env:AGENT_SEO_PROFILE_DIR) { $env:AGENT_SEO_PROFILE_DIR } else { Join-Path $HOME '.config/agent-seo' }
$McpConfigPath = switch ($Harness) {
    'claude' { Join-Path $HOME '.claude.json' }
    'cursor' { Join-Path $HOME '.cursor/mcp.json' }
    'gemini' { Join-Path $HOME '.gemini/settings.json' }
    default  { Join-Path $ProfileRoot 'mcp.json' }
}
$HarnessPy = Join-Path $PSScriptRoot '../../scripts/agent_harness.py'
if (-not (Test-Path $HarnessPy)) { $HarnessPy = Join-Path $SkillsRoot 'seo/scripts/agent_harness.py' }

function Test-Cmd($name) {
    $null = Get-Command $name -ErrorAction SilentlyContinue
    return $?
}

if (-not (Test-Cmd node)) { throw "Node.js 22+ is required." }
$nodeMajor = [int](((node -v) -replace 'v', '') -split '\.')[0]
if ($nodeMajor -lt 22) { throw "Node.js 22+ is required (found v$nodeMajor)." }
if (-not (Test-Cmd npx)) { throw "Node 22+ / npx is required." }

$SkillDir = $SkillsRoot
# MCP servers go to the harness MCP config ($McpConfigPath above).
$McpConfigJson = $McpConfigPath

if (-not (Test-Path (Join-Path $SkillDir "seo"))) {
    Write-Host "Install agent-seo first:"
    Write-Host "  git clone --depth 1 --branch v2.7.1 https://github.com/benih-dev/agent-seo.git"
    Write-Host "  powershell -ExecutionPolicy Bypass -File agent-seo\install.ps1"
    throw "agent-seo base skills are not installed in $SkillDir."
}

$Token = Read-Host "Ahrefs API token" -AsSecureString
$Plain = [System.Net.NetworkCredential]::new("", $Token).Password
if (-not $Plain) { throw "No token provided." }

$SourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$SkillTarget = Join-Path $SkillDir "seo-ahrefs"
New-Item -ItemType Directory -Path $SkillTarget -Force | Out-Null
$skillRaw = [System.IO.File]::ReadAllText((Join-Path $SourceDir "skills/seo-ahrefs/SKILL.md"))
$skillRewritten = $skillRaw.Replace('$HOME/.agents/skills/', $SkillsRootFwd)
[System.IO.File]::WriteAllText((Join-Path $SkillTarget "SKILL.md"), $skillRewritten, (New-Object System.Text.UTF8Encoding $false))
Write-Host "[OK] Installed skill: $SkillTarget"

# Pre-warm (ignore non-fatal npm stderr notices under Stop).
try {
    $ErrorActionPreference = "Continue"
    & npx --yes --package=@ahrefs/mcp@0.0.11 mcp --help *> $null
} finally {
    $ErrorActionPreference = "Stop"
}

# Merge the harness MCP config.
$settingsContent = if (Test-Path $McpConfigJson) { [System.IO.File]::ReadAllText($McpConfigJson) | ConvertFrom-Json } else { [pscustomobject]@{} }
if (-not $settingsContent.mcpServers) { $settingsContent | Add-Member -NotePropertyName mcpServers -NotePropertyValue ([pscustomobject]@{}) -Force }
$settingsContent.mcpServers | Add-Member -NotePropertyName 'ahrefs' -NotePropertyValue @{
    command = 'npx'
    args = @('--yes', '--package=@ahrefs/mcp@0.0.11', 'mcp')
    env = @{ AHREFS_API_TOKEN = $Plain }
} -Force
# Write atomically: stage to a temp file in the same directory, then swap
# it into place, so a crash mid-write never leaves the harness MCP config truncated
# or half-written (it is shared with Claude Code and other installers).
# -Depth 100 (not the ConvertTo-Json default of 2) so an existing
# the harness MCP config with deeply nested config round-trips intact.
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $McpConfigPath) | Out-Null
$TempConfigJson = Join-Path (Split-Path -Parent $McpConfigJson) ".agent-seo.$([guid]::NewGuid().ToString('N')).tmp"
$jsonText = $settingsContent | ConvertTo-Json -Depth 100
# Write without a byte-order mark: on Windows PowerShell 5.1, Set-Content -Encoding UTF8
# emits a BOM and Node's JSON.parse rejects it, which would make the harness MCP config unreadable.
[System.IO.File]::WriteAllText($TempConfigJson, $jsonText, (New-Object System.Text.UTF8Encoding $false))
# Restrict the staged temp file to the current user by SID before swapping it
# into place, eliminating any window where credentials inherit parent ACLs.
try {
    $Sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    & icacls $TempConfigJson /inheritance:r /grant:r "*$($Sid):F" | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  Note: could not restrict $McpConfigPath ACL; review manually." -ForegroundColor Yellow
    }
} catch {
    Write-Host "  Note: could not restrict $McpConfigPath ACL; review manually." -ForegroundColor Yellow
}
Move-Item -Path $TempConfigJson -Destination $McpConfigJson -Force
if ($Harness -eq 'codex') {
    # Codex reads MCP servers from $CODEX_HOME/config.toml (TOML); mirror the entry there.
    $SyncPy = Get-Command py, python3, python -ErrorAction SilentlyContinue | Select-Object -First 1
    $Synced = $false
    if ($SyncPy) { & $SyncPy.Source $HarnessPy codex-sync --name ahrefs | Out-Null; $Synced = ($LASTEXITCODE -eq 0) }
    if ($Synced) { Write-Host "Mirrored ahrefs into the Codex config." } else { Write-Host "! Run: python $HarnessPy codex-sync --name ahrefs" }
}
Write-Host "Wrote mcpServers.ahrefs to $McpConfigJson"

Write-Host ""
Write-Host "Done. Start a new agent session and ask for: seo ahrefs metrics <url>"
