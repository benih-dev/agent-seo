# Agent SEO: Claude Code notes

All project instructions live in `AGENTS.md`, which applies to every harness:

@AGENTS.md

Claude Code specifics:

- Install with `./install.sh --harness claude` (or `install.ps1 -Harness claude`).
  Skills go to `~/.claude/skills` and the specialist agents are linked into
  `~/.claude/agents`.
- The optional guard hooks in `hooks/hooks.json` use the Claude Code hook
  protocol. After installing, copy them into `~/.claude/settings.json`; the
  installer already rewrote their paths to your skills root.
- Extension installers called with `--harness claude` register MCP servers in
  `~/.claude.json`.
