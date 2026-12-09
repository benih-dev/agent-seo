# Agent SEO: PostHog extension installer (Windows).
#
# Copies the skill and agent into the selected harness skills root (-Harness,
# default ~/.agents/skills) and can register the PostHog MCP server there. Data
# comes from the PostHog MCP server, so no credential is collected or stored here.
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
$SkillDir = $SkillsRoot
$AgentsDir = Join-Path $SkillsRoot "seo/agents"
$SourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not (Test-Path (Join-Path $SkillDir "seo"))) { throw "agent-seo is not installed in $SkillDir. Run install.ps1 -Harness $Harness from the repository root, then rerun this installer." }
$SkillTarget = Join-Path $SkillDir "seo-posthog"
New-Item -ItemType Directory -Path $SkillTarget -Force | Out-Null
Copy-Item (Join-Path $SourceDir "skills/seo-posthog/SKILL.md") (Join-Path $SkillTarget "SKILL.md") -Force
Write-Host "Installed skill: $SkillTarget"

New-Item -ItemType Directory -Path $AgentsDir -Force | Out-Null
$AgentTarget = Join-Path $AgentsDir "seo-posthog.md"
Copy-Item (Join-Path $SourceDir "agents/seo-posthog.md") $AgentTarget -Force
Write-Host "Installed agent: $AgentTarget"

Write-Host ""
$Reply = Read-Host "Register the PostHog MCP server (https://mcp.posthog.com/mcp) for $Harness? [y/N]"
if ($Reply -match '^[Yy]$') {
    $RegPy = Get-Command py, python3, python -ErrorAction SilentlyContinue | Select-Object -First 1
    $Registered = $false
    if ($RegPy) {
        & $RegPy.Source $HarnessPy mcp-add-http --harness $Harness --name posthog --url https://mcp.posthog.com/mcp
        # A native command's non-zero exit does not throw, even with Stop.
        $Registered = ($LASTEXITCODE -eq 0)
    }
    if ($Registered) {
        Write-Host "MCP server registered. Authenticate it from your agent's MCP settings on first use."
    } else {
        Write-Host "! Could not register the MCP server. See extensions/posthog/docs/POSTHOG-SETUP.md"
    }
}

Write-Host ""
Write-Host "Use read-only PostHog access when you authenticate (see the setup doc)."
Write-Host "Done. Verify from your agent with: seo posthog check"
Write-Host "Full docs: extensions/posthog/docs/POSTHOG-SETUP.md"
