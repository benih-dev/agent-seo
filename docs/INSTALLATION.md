# Installation Guide

## Prerequisites

- **Python 3.11 to 3.14** with pip. Python 3.10 reached end of life in October 2026, and 3.15 waits on the Google Ads client library
- **Git** for cloning the repository
- **Claude Code CLI** installed and configured
- **Node.js** on your `PATH`. Every plugin hook in `hooks/hooks.json`, including the PreToolUse security and DataForSEO budget guard, is started through `node`; without it the hooks do not run and tool calls go through unguarded. Any current Node.js release runs the hooks; extensions that install an MCP server or Unlighthouse require Node.js 22 or newer

Optional:
- **Playwright Chromium** - install.sh attempts this automatically; failure is non-fatal; needed only for SPA rendering and screenshots

## Quick Install

### Plugin Install (Claude Code 1.0.33+)

The recommended path. Inside Claude Code:

```
/plugin marketplace add benih-dev/agent-seo
/plugin install agent-seo@agricidaniel-agent-seo
/seo setup
```

Plugin installation does not run package managers. `/seo setup` is an explicit,
one-time provisioning step that writes the virtual environment and browser only
to Claude's persistent plugin data. Use `/seo doctor` for a read-only check.

### Manual Install (Unix, macOS, Linux)

```bash
git clone --depth 1 https://github.com/benih-dev/agent-seo.git
bash agent-seo/install.sh
```

The clone lets you read `install.sh` first. The script does not install from that clone: it downloads the release tag pinned inside it and installs those files. Set `AGENT_SEO_TAG` to install another tag or branch.

Review-then-run alternative:

```bash
curl -fsSL https://raw.githubusercontent.com/benih-dev/agent-seo/v2.7.1/install.sh > install.sh
cat install.sh        # review
bash install.sh       # run when satisfied
rm install.sh
```

### Manual Install (Windows, PowerShell)

```powershell
git clone --depth 1 https://github.com/benih-dev/agent-seo.git
powershell -ExecutionPolicy Bypass -File agent-seo\install.ps1
```

The Windows path uses `git clone` rather than `irm | iex` because Claude Code's own security guardrails flag piped remote-script execution. Inspect `install.ps1` before running.

## Manual Installation

1. **Clone the repository**

```bash
git clone https://github.com/benih-dev/agent-seo.git
cd agent-seo
```

2. **Run the installer**

```bash
./install.sh
```

3. **Verify the managed runtime**

The installer delegates dependency and Chromium provisioning to the same runtime
used by every skill. It creates `~/.agents/skills/seo/.venv/` and never falls
back to global or user package installation.

```bash
~/.agents/skills/seo/scripts/agent-seo doctor
```

If core setup failed, rerun the inspected installer. If only Chromium failed,
the installer reports a degraded result and raw-fetch analysis remains available.

Chromium runs with its sandbox wherever the system can start it. On Ubuntu
23.10 and later, in most containers and as root it cannot, so pages are
rendered without the sandbox and a warning says so (`"sandbox": false` in JSON
results). Set `AGENT_SEO_CHROMIUM_REQUIRE_SANDBOX=1` to fail instead. See
[Troubleshooting](TROUBLESHOOTING.md) for how to enable the sandbox.

## Installation Paths

The installer copies files to:

| Component | Path |
|-----------|------|
| Main skill | `~/.agents/skills/seo/` |
| Sub-skills | `~/.agents/skills/seo-*/` |
| Subagents | `~/.agents/skills/seo/agents/seo-*.md` |
| Runtime launcher | `~/.agents/skills/seo/scripts/agent-seo` |
| Isolated Python | `~/.agents/skills/seo/.venv/` |

## Verify Installation

1. Start Claude Code:

```bash
claude
```

2. Check that the skill is loaded:

```
/seo
```

You should see a help message or prompt for a URL.

## Uninstallation

If installed as a plugin:

```
/plugin uninstall agent-seo@agricidaniel-agent-seo
/plugin marketplace remove agricidaniel-agent-seo
```

If installed manually, run the uninstaller from a fresh clone:

```bash
git clone --depth 1 https://github.com/benih-dev/agent-seo.git
bash agent-seo/uninstall.sh
```

`uninstall.sh` (and `uninstall.ps1` on Windows) removes `~/.agents/skills/seo/`, every `~/.agents/skills/seo-*/` directory and every `~/.agents/skills/seo/agents/seo-*.md` file, and nothing else. Do not maintain a hand-coded `rm` list. The shipped uninstaller is the canonical source.

Credentials and DataForSEO spend records in `~/.config/agent-seo/` (or your `AGENT_SEO_PROFILE_DIR` directory) and extension MCP server entries in `~/.claude.json` are left in place. Delete that directory yourself, and remove each MCP entry with that extension's own `uninstall.sh` (for example `bash agent-seo/extensions/dataforseo/uninstall.sh`) or with `claude mcp remove <name>`.

## Upgrading

To upgrade to the latest released version, clone the release tag, inspect the scripts, then run the uninstaller and installer locally:

```bash
git clone --depth 1 --branch v2.7.1 https://github.com/benih-dev/agent-seo.git
# Inspect agent-seo/uninstall.sh and agent-seo/install.sh before running
bash agent-seo/uninstall.sh
bash agent-seo/install.sh
```

## Troubleshooting

### "Skill not found" error

Ensure the skill is installed in the correct location:

```bash
ls ~/.agents/skills/seo/SKILL.md
```

If the file doesn't exist, re-run the installer.

### Python dependency errors

Run the managed setup again:

```bash
~/.agents/skills/seo/scripts/agent-seo setup
```

### Playwright screenshot errors

Run the managed setup again and inspect the result:

```bash
~/.agents/skills/seo/scripts/agent-seo setup
~/.agents/skills/seo/scripts/agent-seo doctor
```

### Permission errors on Unix

Make sure scripts are executable:

```bash
chmod +x ~/.agents/skills/seo/scripts/*.py
```
