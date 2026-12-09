# PostHog extension setup

This extension lets agent-seo use the PostHog MCP server as an analytics source,
the same way the Matomo extension uses the Matomo Reporting API. It stores no
credentials: authentication belongs to the MCP server.

> **Use read-only access.** The PostHog MCP `exec` tool can read data and also
> create, update and delete PostHog objects (insights, dashboards, feature
> flags and more). agent-seo only ever needs to read, and its read-only rule is
> an instruction to the agent, not a technical limit. Authenticate the MCP
> server with a read-only scoped personal API key, or sign in as a member whose
> access to the project is read-only, so a write cannot succeed.

## 1. Install

```bash
./extensions/posthog/install.sh
```

On Windows, run `.\extensions\posthog\install.ps1` in PowerShell.

Run it from the repository with the same `--harness` you installed agent-seo
with. It copies the skill to `<skills root>/seo-posthog/` and the agent to
`<skills root>/seo/agents/seo-posthog.md`, then offers to register the MCP
server in that harness's MCP config (see the table in `AGENTS.md`).

## 2. Connect the MCP server

Manual equivalent (pick your harness):

```bash
"$HOME/.agents/skills/seo/scripts/agent-seo" run agent_harness.py mcp-add-http --harness codex --name posthog --url https://mcp.posthog.com/mcp
codex mcp add posthog --url https://mcp.posthog.com/mcp      # Codex CLI
claude mcp add --transport http posthog https://mcp.posthog.com/mcp   # Claude Code
```

Then authenticate from your agent's MCP settings (`codex mcp login posthog`,
`/mcp` in Claude Code, Cursor's MCP panel), with the read-only login
or key recommended above. For EU Cloud or self-hosted PostHog, use the matching
MCP URL from the PostHog docs. Check the PostHog MCP documentation for the
current URL, auth options and how to scope a key to read-only.

The server exposes one tool, `exec`. Registered as `posthog` (the command
above, and what the installer runs) it appears as `mcp__posthog__exec`;
registered as `PostHog` it appears as `mcp__PostHog__exec`. The agent's `tools`
allowlist and the audit orchestrator accept both spellings. Queries go through
`call execute-sql {"query": "..."}`.

## 3. Use

```
/seo posthog check
/seo posthog organic
/seo posthog referrers
```

During `/seo audit`, the agent is spawned when PostHog MCP tools are available.

## Limits

- Organic search uses `session.$channel_type = 'Organic Search'` (fallback:
  `$referring_domain`), so numbers will not match GA4 or Matomo exactly
- No organic keyword data (use Search Console via `seo-google`)
- Requires `$pageview` events with referrer properties captured
- Queries run as HogQL via `execute-sql`. Sub-tool names can change between
  PostHog MCP versions, so the agent runs `info` before each new tool

## Uninstall

```bash
./extensions/posthog/uninstall.sh
```

This removes the copied skill and agent and the `posthog` MCP entry from the
selected harness's config (`--harness`).
