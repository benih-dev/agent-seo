# DataForSEO Extension Installer for Agent SEO (Windows)
# PowerShell installation script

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

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "|   DataForSEO Extension - Installer   |" -ForegroundColor Cyan
Write-Host "|   For Agent SEO                     |" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# Check prerequisites
$SeoSkillDir = (Join-Path $SkillsRoot "seo")
if (-not (Test-Path $SeoSkillDir)) {
    Write-Host "[X] Agent SEO is not installed." -ForegroundColor Red
    Write-Host "  Install it first:"
    Write-Host "    git clone --depth 1 --branch v2.7.1 https://github.com/benih-dev/agent-seo.git"
    Write-Host "    powershell -ExecutionPolicy Bypass -File agent-seo\install.ps1"
    exit 1
}
Write-Host "[OK] Agent SEO detected" -ForegroundColor Green

$nodeCmd = Get-Command -Name node -ErrorAction SilentlyContinue
if ($null -eq $nodeCmd) {
    Write-Host "[X] Node.js is required but not installed." -ForegroundColor Red
    Write-Host "  Install Node.js 22+: https://nodejs.org/"
    exit 1
}

$nodeVersion = (node -v) -replace 'v','' -split '\.' | Select-Object -First 1
if ([int]$nodeVersion -lt 22) {
    Write-Host "[X] Node.js 22+ required (found v$nodeVersion)." -ForegroundColor Red
    exit 1
}
Write-Host "[OK] Node.js $(node -v) detected" -ForegroundColor Green

$npxCmd = Get-Command -Name npx -ErrorAction SilentlyContinue
if ($null -eq $npxCmd) {
    Write-Host "[X] npx is required but not found (comes with npm)." -ForegroundColor Red
    exit 1
}
Write-Host "[OK] npx detected" -ForegroundColor Green

# Prompt for credentials
Write-Host ""
Write-Host "DataForSEO API credentials required." -ForegroundColor Yellow
Write-Host "Sign up at: https://app.dataforseo.com/register"
Write-Host ""

$DfseUsername = Read-Host "DataForSEO username (email)"
if ([string]::IsNullOrEmpty($DfseUsername)) {
    Write-Host "[X] Username cannot be empty." -ForegroundColor Red
    exit 1
}

$DfsePasswordSecure = Read-Host "DataForSEO password" -AsSecureString
$DfsePassword = [Runtime.InteropServices.Marshal]::PtrToStringBSTR(
    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($DfsePasswordSecure)
)
if ([string]::IsNullOrEmpty($DfsePassword)) {
    Write-Host "[X] Password cannot be empty." -ForegroundColor Red
    exit 1
}

# Determine source directory
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
if (Test-Path "$ScriptDir\skills\seo-dataforseo\SKILL.md") {
    $SourceDir = $ScriptDir
} elseif (Test-Path "$ScriptDir\extensions\dataforseo\skills\seo-dataforseo\SKILL.md") {
    $SourceDir = "$ScriptDir\extensions\dataforseo"
} else {
    Write-Host "[X] Cannot find extension source files." -ForegroundColor Red
    Write-Host "  Run this script from the agent-seo repo."
    exit 1
}

# Set paths
$SkillDir = (Join-Path $SkillsRoot "seo-dataforseo")
$AgentDir = (Join-Path $SkillsRoot "seo/agents")
# MCP servers go to the harness MCP config ($McpConfigPath above).
$McpConfigFile = $McpConfigPath
$FieldConfigPath = "$SeoSkillDir\dataforseo-field-config.json"

# Install skill
Write-Host ""
Write-Host "-> Installing DataForSEO skill..." -ForegroundColor Yellow
New-Item -ItemType Directory -Force -Path $SkillDir | Out-Null
$skillRaw = [System.IO.File]::ReadAllText("$SourceDir\skills\seo-dataforseo\SKILL.md")
$skillRewritten = $skillRaw.Replace('$HOME/.agents/skills/', $SkillsRootFwd)
[System.IO.File]::WriteAllText("$SkillDir\SKILL.md", $skillRewritten, (New-Object System.Text.UTF8Encoding $false))

# Install agent
Write-Host "-> Installing DataForSEO agent..." -ForegroundColor Yellow
New-Item -ItemType Directory -Force -Path $AgentDir | Out-Null
$agentRaw = [System.IO.File]::ReadAllText("$SourceDir\agents\seo-dataforseo.md")
$agentRewritten = $agentRaw.Replace('$HOME/.agents/skills/', $SkillsRootFwd)
[System.IO.File]::WriteAllText("$AgentDir\seo-dataforseo.md", $agentRewritten, (New-Object System.Text.UTF8Encoding $false))

# Install field config
Write-Host "-> Installing field config..." -ForegroundColor Yellow
Copy-Item -Force "$SourceDir\field-config.json" $FieldConfigPath

# Merge MCP config into the harness MCP config
Write-Host "-> Configuring MCP server..." -ForegroundColor Yellow

$settingsContent = if (Test-Path $McpConfigFile) { [System.IO.File]::ReadAllText($McpConfigFile) | ConvertFrom-Json } else { [pscustomobject]@{} }
if (-not $settingsContent.mcpServers) { $settingsContent | Add-Member -NotePropertyName mcpServers -NotePropertyValue ([pscustomobject]@{}) -Force }
$settingsContent.mcpServers | Add-Member -NotePropertyName 'dataforseo' -NotePropertyValue @{
    command = 'npx'
    args = @('-y', 'dataforseo-mcp-server@2.8.10')
    env = @{
        DATAFORSEO_USERNAME = $DfseUsername
        DATAFORSEO_PASSWORD = $DfsePassword
        ENABLED_MODULES = 'SERP,KEYWORDS_DATA,ONPAGE,DATAFORSEO_LABS,BACKLINKS,DOMAIN_ANALYTICS,BUSINESS_DATA,CONTENT_ANALYSIS,AI_OPTIMIZATION'
        FIELD_CONFIG_PATH = $FieldConfigPath
    }
} -Force
# Write atomically: stage to a temp file in the same directory, then swap
# it into place, so a crash mid-write never leaves the harness MCP config truncated
# or half-written (it is shared with Claude Code and other installers).
# -Depth 100 (not the ConvertTo-Json default of 2) so an existing
# the harness MCP config with deeply nested config round-trips intact.
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $McpConfigPath) | Out-Null
$TempConfigFile = Join-Path (Split-Path -Parent $McpConfigFile) ".agent-seo.$([guid]::NewGuid().ToString('N')).tmp"
$jsonText = $settingsContent | ConvertTo-Json -Depth 100
# Write without a byte-order mark: on Windows PowerShell 5.1, Set-Content -Encoding UTF8
# emits a BOM and Node's JSON.parse rejects it, which would make the harness MCP config unreadable.
[System.IO.File]::WriteAllText($TempConfigFile, $jsonText, (New-Object System.Text.UTF8Encoding $false))
# Restrict the staged temp file to the current user by SID before swapping it
# into place, eliminating any window where credentials inherit parent ACLs.
try {
    $Sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    & icacls $TempConfigFile /inheritance:r /grant:r "*$($Sid):F" | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  Note: could not restrict $McpConfigPath ACL; review manually." -ForegroundColor Yellow
    }
} catch {
    Write-Host "  Note: could not restrict $McpConfigPath ACL; review manually." -ForegroundColor Yellow
}
Move-Item -Path $TempConfigFile -Destination $McpConfigFile -Force
if ($Harness -eq 'codex') {
    # Codex reads MCP servers from $CODEX_HOME/config.toml (TOML); mirror the entry there.
    $SyncPy = Get-Command py, python3, python -ErrorAction SilentlyContinue | Select-Object -First 1
    $Synced = $false
    if ($SyncPy) { & $SyncPy.Source $HarnessPy codex-sync --name dataforseo | Out-Null; $Synced = ($LASTEXITCODE -eq 0) }
    if ($Synced) { Write-Host "Mirrored dataforseo into the Codex config." } else { Write-Host "! Run: python $HarnessPy codex-sync --name dataforseo" }
}
Write-Host "  [OK] MCP server configured in $McpConfigPath" -ForegroundColor Green

# Pre-warm npx package
Write-Host "-> Pre-downloading dataforseo-mcp-server..." -ForegroundColor Yellow
try {
    & npx -y dataforseo-mcp-server@2.8.10 --help 2>&1 | Out-Null
} catch {
    # Ignore errors from pre-warm
}

Write-Host ""
Write-Host "[OK] DataForSEO extension installed successfully!" -ForegroundColor Green
Write-Host ""
Write-Host "Usage:" -ForegroundColor Cyan
Write-Host "  1. Start a new session in your agent (Codex, Devin, Claude Code, Cursor, Gemini CLI, ...)."
Write-Host "  2. Run commands:"
Write-Host "     seo dataforseo serp best coffee shops"
Write-Host "     seo dataforseo keywords seo tools"
Write-Host "     seo dataforseo backlinks example.com"
Write-Host "     seo dataforseo ai-mentions your brand"
Write-Host ""
Write-Host "All 23 commands: see extensions\dataforseo\README.md"
Write-Host "To uninstall: .\extensions\dataforseo\uninstall.ps1"
