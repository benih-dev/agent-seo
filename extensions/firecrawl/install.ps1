# Firecrawl Extension Installer for Agent SEO (Windows)
$ErrorActionPreference = 'Stop'

Write-Host "====================================" -ForegroundColor Cyan
Write-Host "  Firecrawl Extension - Installer" -ForegroundColor Cyan
Write-Host "  For Agent SEO" -ForegroundColor Cyan
Write-Host "====================================" -ForegroundColor Cyan
Write-Host ""

$SkillDir = (Join-Path $SkillsRoot "seo-firecrawl")
$SeoSkillDir = (Join-Path $SkillsRoot "seo")
# MCP servers go to the harness MCP config ($McpConfigPath above).
$McpConfigFile = $McpConfigPath

# Check prerequisites
if (-not (Test-Path $SeoSkillDir)) {
    Write-Host "x Agent SEO is not installed." -ForegroundColor Red
    Write-Host "  Install it first:"
    Write-Host "    git clone --depth 1 --branch v2.7.1 https://github.com/benih-dev/agent-seo.git"
    Write-Host "    powershell -ExecutionPolicy Bypass -File agent-seo\install.ps1"
    exit 1
}
Write-Host "v Agent SEO detected" -ForegroundColor Green

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    Write-Host "x Node.js 22+ is required but not installed." -ForegroundColor Red
    exit 1
}
$nodeVersion = (node -v 2>$null) -replace 'v',''
if (-not $nodeVersion) {
    Write-Host "x Node.js 22+ is required but not installed." -ForegroundColor Red
    exit 1
}
$major = [int]($nodeVersion -split '\.')[0]
if ($major -lt 22) {
    Write-Host "x Node.js 22+ required (found v$nodeVersion)." -ForegroundColor Red
    exit 1
}
Write-Host "v Node.js v$nodeVersion detected" -ForegroundColor Green

# Prompt for API key
Write-Host ""
Write-Host "Firecrawl API key required." -ForegroundColor Yellow
Write-Host "Sign up at: https://www.firecrawl.dev/app/sign-up"
Write-Host "Free tier: 500 credits/month"
Write-Host ""

$apiKey = Read-Host "Firecrawl API key" -AsSecureString
$apiKeyPlain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR(
    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($apiKey))
if ([string]::IsNullOrWhiteSpace($apiKeyPlain)) {
    Write-Host "x API key cannot be empty." -ForegroundColor Red
    exit 1
}

# Determine source directory
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$SourceDir = $null
if (Test-Path "$ScriptDir\skills\seo-firecrawl\SKILL.md") {
    $SourceDir = $ScriptDir
} elseif (Test-Path "$ScriptDir\extensions\firecrawl\skills\seo-firecrawl\SKILL.md") {
    $SourceDir = "$ScriptDir\extensions\firecrawl"
} else {
    Write-Host "x Cannot find extension source files." -ForegroundColor Red
    exit 1
}

# Install skill
Write-Host ""
Write-Host "=> Installing Firecrawl skill..." -ForegroundColor Yellow
New-Item -ItemType Directory -Force -Path $SkillDir | Out-Null
Copy-Item "$SourceDir\skills\seo-firecrawl\SKILL.md" "$SkillDir\SKILL.md" -Force

# Configure MCP server
Write-Host "=> Configuring MCP server..." -ForegroundColor Yellow
$settingsContent = if (Test-Path $McpConfigFile) { [System.IO.File]::ReadAllText($McpConfigFile) | ConvertFrom-Json } else { [pscustomobject]@{} }
if (-not $settingsContent.mcpServers) { $settingsContent | Add-Member -NotePropertyName mcpServers -NotePropertyValue ([pscustomobject]@{}) -Force }
$settingsContent.mcpServers | Add-Member -NotePropertyName 'firecrawl-mcp' -NotePropertyValue @{
    command = 'npx'
    args = @('-y', 'firecrawl-mcp@3.11.0')
    env = @{ FIRECRAWL_API_KEY = $apiKeyPlain }
} -Force
# Write atomically: stage to a temp file in the same directory, then swap
# it into place, so a crash mid-write never leaves the harness MCP config truncated
# or half-written (it is shared with Claude Code and other installers).
# -Depth 100 (not the ConvertTo-Json default of 2, or the previous 10) so an
# existing the harness MCP config with deeply nested config round-trips intact.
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
    if ($SyncPy) { & $SyncPy.Source $HarnessPy codex-sync --name firecrawl-mcp | Out-Null; $Synced = ($LASTEXITCODE -eq 0) }
    if ($Synced) { Write-Host "Mirrored firecrawl-mcp into the Codex config." } else { Write-Host "! Run: python $HarnessPy codex-sync --name firecrawl-mcp" }
}
Write-Host "  v MCP server configured" -ForegroundColor Green

# Pre-warm (ignore non-fatal npm stderr notices under Stop)
Write-Host "=> Pre-downloading firecrawl-mcp..." -ForegroundColor Yellow
try {
    $ErrorActionPreference = 'Continue'
    & npx -y firecrawl-mcp@3.11.0 --help *> $null
} finally {
    $ErrorActionPreference = 'Stop'
}

Write-Host ""
Write-Host "v Firecrawl extension installed!" -ForegroundColor Green
Write-Host ""
Write-Host "Usage:"
Write-Host "  seo firecrawl crawl https://example.com"
Write-Host "  seo firecrawl map https://example.com"
Write-Host "  seo firecrawl scrape https://example.com/page"
