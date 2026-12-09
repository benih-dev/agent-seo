# Agent SEO: Shopify Crawler Access extension installer (Windows).
#
# Copies the skill into the selected harness skills root (-Harness, default
# ~/.agents/skills) with its launcher path rewritten to that root.
# No API keys: the crawl credential lives in a project-local .shopify-env. On
# request the installer creates that file from the template, readable by the
# current user only; it never asks for, reads or prints a signature.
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
$SourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not (Test-Path (Join-Path $SkillDir "seo"))) { throw "agent-seo is not installed in $SkillDir. Run install.ps1 -Harness $Harness from the repository root, then rerun this installer." }
$SkillTarget = Join-Path $SkillDir "seo-shopify"
New-Item -ItemType Directory -Path $SkillTarget -Force | Out-Null
# Same rewrite the main installer applies: the canonical $HOME/.agents/skills/ root becomes the absolute skills root.
$Doc = [System.IO.File]::ReadAllText((Join-Path $SourceDir "skills/seo-shopify/SKILL.md"))
$Doc = $Doc.Replace('$HOME/.agents/skills/', $SkillsRootFwd)
[System.IO.File]::WriteAllText((Join-Path $SkillTarget "SKILL.md"), $Doc, (New-Object System.Text.UTF8Encoding $false))
Write-Host "Installed skill: $SkillTarget"
# Optional: start .shopify-env from the template. It will hold a client
# credential, so access is cut down to the current user and an existing file is kept.
$EnvTarget = Join-Path (Get-Location).Path ".shopify-env"
if (Test-Path -LiteralPath $EnvTarget) {
    Write-Host "$EnvTarget already exists; left untouched."
} else {
    Write-Host ""
    Write-Host "The signature belongs in .shopify-env, in the folder you run audits from."
    $Reply = Read-Host "Create $EnvTarget from the template now? [y/N]"
    if ($Reply -match '^[Yy]$') {
        Copy-Item -LiteralPath (Join-Path $SourceDir ".shopify-env.example") -Destination $EnvTarget
        # Windows has no mode bits: drop inherited access and grant only this
        # user, named by SID so a renamed or domain account still matches.
        $Restricted = $false
        try {
            $Sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            & icacls $EnvTarget /inheritance:r /grant:r "*$($Sid):F" | Out-Null
            $Restricted = ($LASTEXITCODE -eq 0)
        } catch { $Restricted = $false }
        if (-not $Restricted) { Write-Host "! Could not restrict access to $EnvTarget. Restrict it by hand before adding a signature." }
        Write-Host "Created $EnvTarget (placeholders only). Keep it out of git."
    }
}
Write-Host ""
Write-Host "Next: issue a Crawler Access signature in the Shopify admin and write it to .shopify-env"
Write-Host "      in your audit folder (template: $SourceDir\.shopify-env.example)."
Write-Host "Done. Start a new agent session so the skill loads, then try: seo shopify https://shop.example"
