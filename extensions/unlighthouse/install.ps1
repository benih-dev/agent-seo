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
if (-not (Get-Command node -ErrorAction SilentlyContinue))   { throw "Node.js 22+ required" }
$nodeMajor = [int](((node -v) -replace 'v', '') -split '\.')[0]
if ($nodeMajor -lt 22)                                       { throw "Node.js 22+ required (found v$nodeMajor)" }
if (-not (Get-Command npx -ErrorAction SilentlyContinue))    { throw "Node 22+ / npx required" }
$SkillDir = $SkillsRoot
if (-not (Test-Path (Join-Path $SkillDir "seo"))) { throw "agent-seo not installed" }
$SourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$SkillTarget = Join-Path $SkillDir "seo-unlighthouse"
New-Item -ItemType Directory -Path $SkillTarget -Force | Out-Null
$skillRaw = [System.IO.File]::ReadAllText((Join-Path $SourceDir "skills/seo-unlighthouse/SKILL.md"))
$skillRewritten = $skillRaw.Replace('$HOME/.agents/skills/', $SkillsRootFwd)
[System.IO.File]::WriteAllText((Join-Path $SkillTarget "SKILL.md"), $skillRewritten, (New-Object System.Text.UTF8Encoding $false))
try {
    $ErrorActionPreference = "Continue"
    & npx --yes --package=unlighthouse@0.13.5 unlighthouse-ci --help *> $null
} finally {
    $ErrorActionPreference = "Stop"
}
Write-Host "Done."
