# Agent SEO - SE Ranking extension installer (Windows / PowerShell).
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
    throw "Python 3 is required (tried AGENT_SEO_PYTHON, py -3, python3, python)."
}
$PyCmd = Resolve-Python

$SkillDir = $SkillsRoot
$ConfigDir = if ($env:AGENT_SEO_PROFILE_DIR) { $env:AGENT_SEO_PROFILE_DIR } else { Join-Path $HOME ".config/agent-seo" }
$ConfigJson = Join-Path $ConfigDir "seranking.json"
$SourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# The key goes to the config file, never into a harness settings file.
if (-not (Test-Path (Join-Path $SkillDir "seo"))) { throw "agent-seo is not installed in $SkillDir. Run install.ps1 -Harness $Harness from the repository root, then rerun this installer." }

$Key = Read-Host "SE Ranking API key" -AsSecureString
$Plain = [System.Net.NetworkCredential]::new("", $Key).Password
if ([string]::IsNullOrWhiteSpace($Plain)) { throw "No key provided." }

$SkillTarget = Join-Path $SkillDir "seo-seranking"
$SkillScripts = Join-Path $SkillTarget "scripts"
$ExtScripts = Join-Path $SkillDir "seo/extensions/seranking/scripts"
New-Item -ItemType Directory -Path $SkillScripts -Force | Out-Null
New-Item -ItemType Directory -Path $ExtScripts -Force | Out-Null
# Same rewrite the main installer applies: the canonical $HOME/.agents/skills/ root becomes the absolute skills root.
$Doc = [System.IO.File]::ReadAllText((Join-Path $SourceDir "skills/seo-seranking/SKILL.md"))
$Doc = $Doc.Replace('$HOME/.agents/skills/', $SkillsRootFwd)
[System.IO.File]::WriteAllText((Join-Path $SkillTarget "SKILL.md"), $Doc, (New-Object System.Text.UTF8Encoding $false))
$AuthSrc = Join-Path $SourceDir "scripts/seranking_auth.py"
Copy-Item -Path $AuthSrc -Destination (Join-Path $SkillScripts "seranking_auth.py") -Force
Copy-Item -Path $AuthSrc -Destination (Join-Path $ExtScripts "seranking_auth.py") -Force
$ApiSrc = Join-Path $SourceDir "scripts/seranking_api.py"
Copy-Item -Path $ApiSrc -Destination (Join-Path $SkillScripts "seranking_api.py") -Force
Copy-Item -Path $ApiSrc -Destination (Join-Path $ExtScripts "seranking_api.py") -Force
Write-Host "Installed skill: $SkillTarget"

$ConfigParent = Split-Path -Parent $ConfigJson
if (-not (Test-Path $ConfigParent)) { New-Item -ItemType Directory -Path $ConfigParent -Force | Out-Null }
$Sid = ""
try {
    $Sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
} catch { $Sid = "" }

$pyScript = @"
import json, os, re, subprocess, sys, tempfile

path = sys.argv[1]
key = os.environ.get('AGENT_SEO_SECRET', '').strip()
if not key:
    sys.exit('x No key provided.')
data = {}
if os.path.exists(path):
    try:
        with open(path, 'r', encoding='utf-8') as fh:
            data = json.load(fh)
    except ValueError:
        sys.exit('x ' + path + ' is not valid JSON. Nothing was changed; fix it and rerun.')
data['SERANKING_API_KEY'] = key
os.makedirs(os.path.dirname(path) or '.', exist_ok=True)
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path) or '.', prefix='.seranking.', suffix='.json')
try:
    with os.fdopen(fd, 'w', encoding='utf-8') as fh:
        json.dump(data, fh, indent=2)
    try:
        os.chmod(tmp, 0o600)
    except OSError:
        pass
    if os.name == 'nt':
        sid = os.environ.get('AGENT_SEO_WIN_SID', '').strip()
        if not sid:
            try:
                res = subprocess.run(['whoami', '/user', '/fo', 'csv', '/nh'], check=False, capture_output=True, text=True, timeout=10)
                m = re.search(r'S-\d-\d+(?:-\d+)+', res.stdout or '')
                if m:
                    sid = m.group(0)
            except Exception:
                sid = ''
        if sid:
            subprocess.run(['icacls', tmp, '/inheritance:r', '/grant:r', '*' + sid + ':F'], check=False, capture_output=True, text=True, timeout=10)
    os.replace(tmp, path)
except BaseException:
    try:
        os.unlink(tmp)
    except OSError:
        pass
    raise
"@
$env:AGENT_SEO_SECRET = $Plain
$env:AGENT_SEO_WIN_SID = $Sid
try {
    $pyScript | & $PyCmd.Exe @($PyCmd.Args + @('-', $ConfigJson))
    # A native command's non-zero exit does not throw, even with Stop.
    if ($LASTEXITCODE -ne 0) { throw "Nothing was saved (python exited $LASTEXITCODE). See the message above." }
} finally {
    Remove-Item Env:AGENT_SEO_SECRET -ErrorAction SilentlyContinue
    Remove-Item Env:AGENT_SEO_WIN_SID -ErrorAction SilentlyContinue
}
Write-Host "Done. Wrote SE Ranking credentials to $ConfigJson (SERANKING_API_KEY env var still overrides)."
Write-Host "Try asking your agent: seo seranking ai-visibility brandname"
