# Installation Guide

## Prerequisites

- **Python 3.11 to 3.14** with pip. Python 3.10 reached end of life in October 2026, and 3.15 waits on the Google Ads client library
- **Git** for cloning the repository
- **A coding agent** that reads Agent Skills folders: OpenAI Codex CLI, Devin, Cursor, Gemini CLI, OpenCode, Claude Code, or any other harness that loads `SKILL.md` folders
- **Node.js** on your `PATH` for the optional guard hooks and for extensions that run an MCP server or Unlighthouse (those need Node.js 22 or newer)

Optional:
- **Playwright Chromium**: the installer attempts this automatically; failure is non-fatal; needed only for SPA rendering and screenshots

## Quick Install

### Unix, macOS, Linux

```bash
git clone --depth 1 https://github.com/benih-dev/agent-seo.git
cd agent-seo
./install.sh --source .
```

With `--source` the installer copies the checkout you just reviewed. Without
it, the script downloads the release tag pinned inside it (`AGENT_SEO_TAG`
overrides the tag or branch).

### Windows (PowerShell)

```powershell
git clone --depth 1 https://github.com/benih-dev/agent-seo.git
powershell -ExecutionPolicy Bypass -File agent-seo\install.ps1 -Source agent-seo
```

Inspect `install.ps1` before running it.

## Choosing a harness

`--harness` (`-Harness` on Windows) picks the skills roots. Names can be
combined with commas; `AGENT_SEO_HARNESS` sets the default.

| `--harness` | Skills root | Notes |
|---|---|---|
| `agents` (default), `generic`, `codex`, `devin`, `gemini`, `opencode` | `~/.agents/skills` | The shared Agent Skills location |
| `cursor` | `~/.agents/skills` plus `~/.cursor/skills` | The second root is a symlink (a junction or copy on Windows) |
| `claude` | `~/.agents/skills` plus `~/.claude/skills` | Specialist agents are also linked into `~/.claude/agents` |

`--dir PATH` (`-Dir`) installs into any other root instead, for example a
project-local `.agents/skills` that Codex and Devin pick up when they work in
that repository:

```bash
./install.sh --source . --dir "$PWD/.agents/skills"
```

Every installed Markdown file has the canonical `$HOME/.agents/skills/` prefix
rewritten to the absolute root, so the launcher path in each skill is correct
wherever it lives.

## Verify the managed runtime

The installer delegates dependency and Chromium provisioning to the same runtime
used by every skill. It creates `<skills root>/seo/.venv/` and never falls
back to global or user package installation. `AGENT_SEO_DATA_DIR` moves the
environment to a dedicated directory, and `AGENT_SEO_PYTHON` picks the
interpreter.

```bash
~/.agents/skills/seo/scripts/agent-seo doctor
```

If core setup failed, rerun the installer. If only Chromium failed,
the installer reports a degraded result and raw-fetch analysis remains available.

Chromium runs with its sandbox wherever the system can start it. On Ubuntu
23.10 and later, in most containers and as root it cannot, so pages are
rendered without the sandbox and a warning says so (`"sandbox": false` in JSON
results). Set `AGENT_SEO_CHROMIUM_REQUIRE_SANDBOX=1` to fail instead. See
[Troubleshooting](TROUBLESHOOTING.md) for how to enable the sandbox.

## Installation Paths

| Component | Path |
|-----------|------|
| Main skill | `~/.agents/skills/seo/` |
| Sub-skills | `~/.agents/skills/seo-*/` |
| Specialist agent briefs | `~/.agents/skills/seo/agents/seo-*.md` |
| Runtime launcher | `~/.agents/skills/seo/scripts/agent-seo` |
| Isolated Python | `~/.agents/skills/seo/.venv/` |
| Credentials | `~/.config/agent-seo/` (or `AGENT_SEO_PROFILE_DIR`) |

## Verify Installation

Start a new session in your agent and ask:

```
seo page https://example.com
```

Harnesses with slash commands also accept `/seo page https://example.com`.

## Extensions and MCP servers

Extension installers take the same `--harness` and write MCP server entries
where that harness reads them:

| Harness | MCP config |
|---|---|
| `agents`, `devin`, `opencode`, `generic` | `~/.config/agent-seo/mcp.json` (an `mcpServers` object to copy into your harness) |
| `codex` | `$CODEX_HOME/config.toml` (default `~/.codex/config.toml`), plus the JSON copy |
| `gemini` | `~/.gemini/settings.json` |
| `cursor` | `~/.cursor/mcp.json` |
| `claude` | `~/.claude.json` |

API keys are stored in `~/.config/agent-seo/` with mode 0600, never in a
harness settings file.

## Optional guard hooks

`hooks/hooks.json` holds a PreToolUse guard (credential-file and DataForSEO
budget protection) and a PostToolUse schema validator in the Claude Code hook
protocol. Claude Code users copy that block into `~/.claude/settings.json`; the
installer already rewrote its paths. Other harnesses can run
`hooks/validate-schema.py <file>` directly.

## Uninstallation

```bash
./uninstall.sh                      # ~/.agents/skills
./uninstall.sh --harness claude     # also the Claude Code copies and agent links
./uninstall.sh --dir "$PWD/.agents/skills"
```

`uninstall.sh` (and `uninstall.ps1` on Windows) removes `seo/` and every
`seo-*/` directory from the selected roots, and the linked agent files for
Claude Code. A symlinked root is unlinked without touching its target.

Credentials and DataForSEO spend records in `~/.config/agent-seo/` (or your
`AGENT_SEO_PROFILE_DIR` directory) and extension MCP server entries are left in
place. Remove an MCP entry with that extension's own `uninstall.sh --harness <name>`.

## Upgrading

```bash
git clone --depth 1 --branch v2.7.1 https://github.com/benih-dev/agent-seo.git
# Inspect agent-seo/uninstall.sh and agent-seo/install.sh before running
bash agent-seo/uninstall.sh
bash agent-seo/install.sh --source agent-seo
```

## Troubleshooting

### "Skill not found" error

```bash
ls ~/.agents/skills/seo/SKILL.md
```

If the file doesn't exist, or your harness reads a different root, rerun the
installer with the right `--harness`.

### Python dependency errors

```bash
~/.agents/skills/seo/scripts/agent-seo setup
```

### Playwright screenshot errors

```bash
~/.agents/skills/seo/scripts/agent-seo setup
~/.agents/skills/seo/scripts/agent-seo doctor
```

### Permission errors on Unix

```bash
chmod +x ~/.agents/skills/seo/scripts/agent-seo
```
