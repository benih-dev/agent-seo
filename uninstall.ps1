#!/usr/bin/env pwsh
# Agent SEO uninstaller (Windows)
#
# Removes the orchestrator skill (seo), every seo-* skill, and the specialist
# agent briefs from each selected skills root. Uses glob enumeration so new
# skills are cleaned up without a new uninstaller.
#
# Usage:
#   .\uninstall.ps1                          # ~\.agents\skills
#   .\uninstall.ps1 -Harness claude,codex    # every root the installer used
#   .\uninstall.ps1 -Dir .\.agents\skills    # project-local install
param(
    [string]$Harness = $(if ($env:AGENT_SEO_HARNESS) { $env:AGENT_SEO_HARNESS } else { 'agents' }),
    [string]$Dir = $env:AGENT_SEO_SKILLS_DIR
)

$ErrorActionPreference = "Stop"

# Keep in step with install.ps1, install.sh and scripts/agent_harness.py.
function Get-HarnessRoot([string]$Name) {
    switch ($Name.Trim().ToLower()) {
        { @('agents','generic','codex','devin','gemini','opencode') -contains $_ } { return (Join-Path $env:USERPROFILE '.agents\skills') }
        { @('claude','claude-code') -contains $_ } { return (Join-Path $env:USERPROFILE '.claude\skills') }
        'cursor' { return (Join-Path $env:USERPROFILE '.cursor\skills') }
        default { throw "Unknown harness: $Name (use agents, codex, devin, gemini, opencode, claude, cursor)" }
    }
}

function Remove-Entry([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($null -eq $item) { return $false }
    if ($item.LinkType) {
        # A junction or symlink: remove the link, never the target.
        $item.Delete()
    } else {
        Remove-Item -LiteralPath $Path -Recurse -Force
    }
    Write-Host "  Removed: $Path" -ForegroundColor Green
    return $true
}

$HarnessList = @($Harness -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$Roots = @()
if ($Dir) { $Roots += [System.IO.Path]::GetFullPath($Dir) }
foreach ($h in $HarnessList) {
    $root = Get-HarnessRoot $h
    if (-not $Dir) { $Roots += $root }
}
$Roots = @($Roots | Select-Object -Unique)
$WantsClaude = @($HarnessList | Where-Object { @('claude','claude-code') -contains $_.ToLower() }).Count -gt 0

Write-Host "=== Uninstalling Agent SEO ===" -ForegroundColor Cyan
$removed = 0
foreach ($root in $Roots) {
    if (-not (Test-Path $root -PathType Container)) { continue }
    foreach ($entry in @(Get-ChildItem -Path $root -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -eq 'seo' -or $_.Name -like 'seo-*' })) {
        if (Remove-Entry $entry.FullName) { $removed++ }
    }
}
if ($WantsClaude) {
    $claudeAgents = Join-Path $env:USERPROFILE '.claude\agents'
    if (Test-Path $claudeAgents -PathType Container) {
        foreach ($agentFile in @(Get-ChildItem -Path $claudeAgents -File -Filter 'seo-*.md' -ErrorAction SilentlyContinue)) {
            if (Remove-Entry $agentFile.FullName) { $removed++ }
        }
    }
}

if ($removed -eq 0) {
    Write-Host "Nothing to remove in: $($Roots -join ', '). Pass the -Harness or -Dir you installed with." -ForegroundColor Yellow
    return
}
Write-Host "=== Agent SEO uninstalled ($removed entries). Profiles in ~\.config\agent-seo were kept. ===" -ForegroundColor Cyan
