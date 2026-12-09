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
function Resolve-Python {
    $candidates = @()
    if ($env:AGENT_SEO_PYTHON) { $candidates += @{ Exe = $env:AGENT_SEO_PYTHON; Args = @() } }
    $candidates += @(
        @{ Exe = 'py'; Args = @('-3') },
        @{ Exe = 'python3'; Args = @() },
        @{ Exe = 'python'; Args = @() }
    )
    foreach ($c in $candidates) {
        if (-not (Get-Command $c.Exe -ErrorAction SilentlyContinue)) { continue }
        try {
            $ErrorActionPreference = "Continue"
            $out = & $c.Exe @($c.Args + @('-c', 'print("OK")')) 2>&1 | Out-String
            if ($LASTEXITCODE -eq 0 -and $out.Trim() -eq 'OK' -and $out -notmatch 'Microsoft Store|WindowsApps|App execution alias|was not found') {
                return $c
            }
        } catch { } finally { $ErrorActionPreference = "Stop" }
    }
    throw "Python 3 required (tried AGENT_SEO_PYTHON, py -3, python3, python)."
}
$PyCmd = Resolve-Python
$SkillDir = $SkillsRoot
$AgentsDir = Join-Path $SkillsRoot "seo/agents"
if (-not (Test-Path (Join-Path $SkillDir "seo"))) { throw "agent-seo not installed" }
$MatomoUrl  = Read-Host "Matomo instance URL (e.g. https://analytics.example.com)"
if (-not $MatomoUrl) { throw "Matomo URL required" }
$TokenSecure = Read-Host "Matomo API token_auth (32-char hex)" -AsSecureString
$TokenPlain = [System.Net.NetworkCredential]::new("", $TokenSecure).Password
if (-not $TokenPlain) { throw "Matomo token_auth required" }
$SiteId = Read-Host "Default site ID (idSite, optional, e.g. 1)"
$SourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent (Split-Path -Parent $SourceDir)
$MatomoAuth = Join-Path $RepoRoot "scripts/matomo_auth.py"
# Every Matomo request goes through the SSRF guard, which refuses private
# addresses unless they are named in AGENT_SEO_LOCAL_TARGETS. Tell the user
# now, with the exact host:port, rather than at the first failed call.
if (Test-Path $MatomoAuth) {
    try {
        $ErrorActionPreference = "Continue"
        $Hint = & $PyCmd.Exe @($PyCmd.Args + @($MatomoAuth, '--local-target-hint', $MatomoUrl)) 2>$null
    } finally {
        $ErrorActionPreference = "Stop"
    }
    if ($Hint) {
        Write-Host ""
        Write-Host "! $MatomoUrl is on a private address."
        Write-Host "  $Hint"
        Write-Host ""
    }
}
$SkillTarget = Join-Path $SkillDir "seo-matomo"
New-Item -ItemType Directory -Path $SkillTarget -Force | Out-Null
$skillRaw = [System.IO.File]::ReadAllText((Join-Path $SourceDir "skills/seo-matomo/SKILL.md"))
$skillRewritten = $skillRaw.Replace('$HOME/.agents/skills/', $SkillsRootFwd)
[System.IO.File]::WriteAllText((Join-Path $SkillTarget "SKILL.md"), $skillRewritten, (New-Object System.Text.UTF8Encoding $false))
$AgentTarget = Join-Path $AgentsDir "seo-matomo.md"
New-Item -ItemType Directory -Path $AgentsDir -Force | Out-Null
$agentRaw = [System.IO.File]::ReadAllText((Join-Path $SourceDir "agents/seo-matomo.md"))
$agentRewritten = $agentRaw.Replace('$HOME/.agents/skills/', $SkillsRootFwd)
[System.IO.File]::WriteAllText($AgentTarget, $agentRewritten, (New-Object System.Text.UTF8Encoding $false))
# Credentials go to matomo.json (0600 on POSIX, an icacls-restricted ACL on
# Windows, written atomically via os.replace) in ~/.config/agent-seo/, or in
# $env:AGENT_SEO_PROFILE_DIR when it is set, not into a harness settings file:
# settings.json is a general-purpose config file that tooling reads, prints,
# and syncs, and an API token has no business in it. matomo_auth.py still
# falls back to the MATOMO_* environment variables.
if (-not (Test-Path $MatomoAuth)) { throw "$MatomoAuth not found" }
$py = @"
import importlib.util, os, sys

# PowerShell 5.1 drops an empty string argument to a native command, so the
# optional site ID may simply not arrive. Tolerate that rather than crashing
# the installer after the token has already been typed.
args = sys.argv[1:]
auth_path, url = args[0], args[1]
site = args[2] if len(args) > 2 else ""
token = os.environ['AGENT_SEO_SECRET']
spec = importlib.util.spec_from_file_location('matomo_auth', auth_path)
matomo_auth = importlib.util.module_from_spec(spec)
sys.modules['matomo_auth'] = matomo_auth
spec.loader.exec_module(matomo_auth)

matomo_auth.save_config({
    'matomo_url': url,
    'matomo_token': token,
    'matomo_site_id': site,
})
print('Wrote Matomo credentials to ' + matomo_auth.CONFIG_PATH)
"@
$env:AGENT_SEO_SECRET = $TokenPlain
try {
    $py | & $PyCmd.Exe @($PyCmd.Args + @('-', $MatomoAuth, $MatomoUrl, $SiteId))
    # A native command's non-zero exit does not throw, even with Stop.
    if ($LASTEXITCODE -ne 0) { throw "Nothing was saved (python exited $LASTEXITCODE). See the message above." }
} finally { Remove-Item Env:AGENT_SEO_SECRET -ErrorAction SilentlyContinue }
Write-Host "Done. MATOMO_URL / MATOMO_API_TOKEN / MATOMO_SITE_ID still override the file."