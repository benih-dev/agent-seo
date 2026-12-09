<!--
  Agent SEO (agent-seo): harness-agnostic SEO audit skill suite for coding agents.
  Fork of claude-seo by Agrici Daniel. MIT licensed.
-->

<h1 align="center">Agent SEO</h1>

<p align="center">
  <b>Free, open-source SEO audits for any coding agent:</b><br />
  Codex, Devin, Cursor, Gemini CLI, OpenCode, Claude Code and every other Agent Skills harness.
</p>

<p align="center">
  <a href="https://github.com/benih-dev/agent-seo/actions/workflows/ci.yml"><img src="https://github.com/benih-dev/agent-seo/actions/workflows/ci.yml/badge.svg" alt="CI" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-yellow.svg" alt="License: MIT" /></a>
  <a href="https://agentskills.io/specification"><img src="https://img.shields.io/badge/Agent%20Skills-compatible-blue" alt="Agent Skills compatible" /></a>
</p>

Agent SEO is a port of [claude-seo](https://github.com/AgriciDaniel/claude-seo)
that no longer depends on Claude Code. The skills, specialist agent briefs,
Python tools, schema templates, reports and extensions are the same; the
plugin manifest, Claude-only paths and Claude-only environment variables are
gone. Skills install as plain [Agent Skills](https://agentskills.io/specification)
folders under `~/.agents/skills`, and every tool runs through one launcher.

Give your agent a website and it runs a full SEO audit, then hands you a
prioritized action plan:

- **Technical SEO.** Crawlability, indexing, sitemaps, robots.txt, redirects, page speed and Core Web Vitals.
- **Content quality.** E-E-A-T, thin pages and topic coverage.
- **Structured data.** Finds, validates and writes Schema.org markup.
- **AI search (GEO) and agent readiness.** AI Overviews, ChatGPT, Perplexity and Gemini citability, llms.txt, WebMCP and Lighthouse Agentic Browsing.
- **Local, e-commerce and international SEO.** Google Business Profile, reviews, product pages and hreflang.
- **Reports.** PDF, interactive HTML and Excel workbooks.

It is built from 29 sub-skills (22 core + 1 orchestrator + 1 framework
integration + 5 extension mirrors) and 20 sub-agents. Harnesses with subagents
(Devin, Codex, Claude Code) run the specialists in parallel; the others run
them inline.

## Install

You need Python 3.11 to 3.14, Git and Node.js (Node.js 22 or newer only for
the MCP and Unlighthouse extensions).

```bash
git clone --depth 1 https://github.com/benih-dev/agent-seo.git
cd agent-seo
./install.sh --source .                  # ~/.agents/skills: Codex, Devin, Gemini CLI, OpenCode
./install.sh --source . --harness cursor # also ~/.cursor/skills
./install.sh --source . --harness claude # also ~/.claude/skills and ~/.claude/agents
./install.sh --source . --dir .agents/skills  # project-local
```

Without `--source` the installer downloads the release tag pinned inside it
(override with `AGENT_SEO_TAG`). Several harnesses can be named at once:
`--harness codex,cursor`.

Windows (PowerShell):

```powershell
git clone --depth 1 https://github.com/benih-dev/agent-seo.git
powershell -ExecutionPolicy Bypass -File agent-seo\install.ps1 -Source agent-seo -Harness codex
```

The installer builds an isolated Python environment and Chromium through
`~/.agents/skills/seo/scripts/agent-seo setup`; check it any time with
`~/.agents/skills/seo/scripts/agent-seo doctor`. See [docs/INSTALLATION.md](docs/INSTALLATION.md).

| Harness | Where skills load from |
|---|---|
| OpenAI Codex CLI | `~/.agents/skills` (or `.agents/skills` in the repository) |
| Devin | `~/.agents/skills` or `.agents/skills` in the repository |
| Gemini CLI, OpenCode, other Agent Skills harnesses | `~/.agents/skills` |
| Cursor | `~/.cursor/skills` (`--harness cursor`) |
| Claude Code (optional) | `~/.claude/skills` (`--harness claude`) |
| Antigravity, Cline, Aider | Open the repository; they read [AGENTS.md](AGENTS.md) |

## Use

Ask in plain language, or use a slash command where your harness has them:

```
seo audit https://example.com
seo page https://example.com/pricing
seo schema https://example.com
seo geo https://example.com
seo google report
```

The full list is in [docs/COMMANDS.md](docs/COMMANDS.md). Tools can also be run
directly:

```bash
~/.agents/skills/seo/scripts/agent-seo run page_checks.py https://example.com --json
```

## Extensions

Eleven optional extensions add live data. Each installer takes the same
`--harness` (`-Harness` on Windows) and writes MCP servers to that harness's
config: `~/.config/agent-seo/mcp.json` by default, `$CODEX_HOME/config.toml`
for Codex, `~/.gemini/settings.json`, `~/.cursor/mcp.json` or `~/.claude.json`.
API keys are stored in `~/.config/agent-seo/` (mode 0600), never in a harness
settings file.

- **MCP:** DataForSEO, Firecrawl, Banana (image generation), Ahrefs, PostHog
- **API key or local:** SE Ranking, Profound, Bing Webmaster + IndexNow, Matomo, Unlighthouse, Shopify

```bash
./extensions/dataforseo/install.sh --harness codex
```

## Uninstall

```bash
./uninstall.sh                      # ~/.agents/skills
./uninstall.sh --harness claude     # also the Claude Code copies
```

Credentials in `~/.config/agent-seo/` and MCP entries are kept; each extension
has its own `uninstall.sh` that removes its MCP entry.

## Privacy and security

No telemetry. Pages you audit are sent to whichever model your agent uses.
Every fetch of a user-supplied or page-derived URL goes through
`scripts/url_safety.py` (SSRF and DNS-rebinding protection). See
[PRIVACY.md](PRIVACY.md) and [SECURITY.md](SECURITY.md).

## Development

```bash
python3 -m venv .venv-test && .venv-test/bin/pip install -r requirements.txt pytest ruff
.venv-test/bin/pytest tests/
./scripts/agent-seo run portability_check.py
./scripts/agent-seo run consistency_check.py
```

Contributor and agent instructions are in [AGENTS.md](AGENTS.md).

## Credits and license

Agent SEO is a fork of [claude-seo](https://github.com/AgriciDaniel/claude-seo)
by [Agrici Daniel](https://github.com/AgriciDaniel) and its contributors
([CONTRIBUTORS.md](CONTRIBUTORS.md)). The FLOW prompts are CC BY 4.0. Everything
else is [MIT](LICENSE).
