# Agent SEO: Firecrawl extension uninstaller (Windows).
# Usage: .\extensions\firecrawl\uninstall.ps1 [-Harness agents|codex|devin|gemini|claude|cursor]
param([string]$Harness = '')
$ErrorActionPreference = 'Stop'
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
$McpConfigFile = switch ($Harness) {
    'claude' { Join-Path $HOME '.claude.json' }
    'cursor' { Join-Path $HOME '.cursor/mcp.json' }
    'gemini' { Join-Path $HOME '.gemini/settings.json' }
    default  { Join-Path $ProfileRoot 'mcp.json' }
}
$HarnessPy = Join-Path $PSScriptRoot '../../scripts/agent_harness.py'
if (-not (Test-Path $HarnessPy)) { $HarnessPy = Join-Path $SkillsRoot 'seo/scripts/agent_harness.py' }

Write-Host "Removing the Firecrawl extension from $SkillsRoot..." -ForegroundColor Yellow
$Targets = @(
    (Join-Path $SkillsRoot 'seo-firecrawl')
)
foreach ($target in $Targets) {
    if (Test-Path $target) {
        Remove-Item -Recurse -Force $target
        Write-Host "  Removed $target" -ForegroundColor Green
    }
}

# Drop the MCP entry. The write is atomic, BOM-free, and owner-only.
if (Test-Path $McpConfigFile) {
    $settings = [System.IO.File]::ReadAllText($McpConfigFile) | ConvertFrom-Json
    if ($settings.mcpServers -and $settings.mcpServers.'firecrawl-mcp') {
        $settings.mcpServers.PSObject.Properties.Remove('firecrawl-mcp')
        $TempConfigFile = Join-Path (Split-Path -Parent $McpConfigFile) ".agent-seo.$([guid]::NewGuid().ToString('N')).tmp"
        $jsonText = $settings | ConvertTo-Json -Depth 100
        [System.IO.File]::WriteAllText($TempConfigFile, $jsonText, (New-Object System.Text.UTF8Encoding $false))
        try {
            $Sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            & icacls $TempConfigFile /inheritance:r /grant:r "*$($Sid):F" | Out-Null
        } catch { }
        Move-Item -Path $TempConfigFile -Destination $McpConfigFile -Force
        Write-Host "  Removed mcpServers.firecrawl-mcp from $McpConfigFile" -ForegroundColor Green
    }
}
if ($Harness -eq 'codex') {
    $SyncPy = Get-Command py, python3, python -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($SyncPy) { & $SyncPy.Source $HarnessPy mcp-remove --harness codex --name firecrawl-mcp | Out-Null }
    if (-not $SyncPy -or $LASTEXITCODE -ne 0) { Write-Host "! Remove [mcp_servers.firecrawl-mcp] from the Codex config.toml by hand." -ForegroundColor Yellow }
}

Write-Host "Firecrawl extension uninstalled. Core Agent SEO skills are unchanged." -ForegroundColor Green
