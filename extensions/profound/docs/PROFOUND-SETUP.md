# Profound extension setup

Profound (https://tryprofound.com) tracks brand mentions across LLMs as
a time-series: the complement to SE Ranking's on-demand sampling.

## Install

```bash
./extensions/profound/install.sh        # Linux / macOS
.\extensions\profound\install.ps1       # Windows
```

The installer detects both plugin and manual (`~/.agents/skills/seo`)
installations:

- On a plugin install, it stores your API key and, because the plugin does
  not bundle the `seo-profound` skill, copies it to
  `~/.agents/skills/seo-profound/` with its launcher path rewritten.
- On a manual install, it copies `seo-profound/SKILL.md` with its
  launcher path rewritten for that root and installs
  `profound_auth.py` and `profound_api.py`.

Credentials are stored atomically in `~/.config/agent-seo/profound.json`
(mode `0600` on Unix; restricted to your Windows user SID via `icacls` on
Windows), never in a harness settings file. Set `AGENT_SEO_PROFILE_DIR`
to use a different config directory. Setting the `PROFOUND_API_KEY`
environment variable overrides the config file.


## Where the skill points

The installed skill calls the agent-seo launcher by absolute path: the
installer rewrites `$HOME/.agents/skills/` to the skills root of the harness you
pick (`--harness agents|codex|devin|gemini|claude|cursor`, default
`~/.agents/skills`). Install the base skills into the same root first
(`./install.sh --harness <name>`), then run this installer with the same
`--harness`.

## Verify

Check credential status without printing the key:

```bash
"$HOME/.agents/skills/seo/scripts/agent-seo" run --extension profound profound_auth.py --status
```

Expected JSON output: `{"configured": true, "source": "config"}` (or
`"env"` when `PROFOUND_API_KEY` is set in the environment).

Then make one real request. The helper reads the key itself, sends it only
to the vendor's API host, and prints the JSON response (never the key):

```bash
"$HOME/.agents/skills/seo/scripts/agent-seo" run --extension profound profound_api.py GET /v1/org/categories
```

It exits with code 2 and "no Profound API key is configured" when the
installer has not been run.

Then test the skill:

```
/seo profound citations "Agent SEO"
```

## Uninstall

```bash
./extensions/profound/uninstall.sh
```

`uninstall.sh` removes `~/.config/agent-seo/profound.json` and the skill copies
in the selected harness skills root (`--harness`).

PowerShell manual removal (default skills root shown):

```powershell
Remove-Item -Recurse -Force "$HOME\.agents\skills\seo-profound" -ErrorAction SilentlyContinue
Remove-Item -Recurse -Force "$HOME\.agents\skills\seo\extensions\profound" -ErrorAction SilentlyContinue
Remove-Item -Force "$HOME\.config\agent-seo\profound.json" -ErrorAction SilentlyContinue
```


## When to use Profound vs. SE Ranking

| Use Profound | Use SE Ranking |
|---|---|
| Trend analysis (week-over-week brand mention drift) | Single-shot SoV measurement |
| ChatGPT + Perplexity deep coverage | All 5 platforms in one call |
| Alerts on citation rate change | Competitor-keyword gap analysis |

The two are complementary, not redundant. Install both for full AI
visibility coverage; install one if budget-constrained.
