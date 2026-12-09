# SE Ranking extension setup

SE Ranking's API exposes traditional SEO data (SERP, backlinks,
competitors) plus AI Share-of-Voice across 5 AI platforms.

## Install

```bash
./extensions/seranking/install.sh        # Linux / macOS
.\extensions\seranking\install.ps1       # Windows
```

The installer targets the skills root of `--harness` (default
`~/.agents/skills`), prompts for an API key (hidden input), and writes
`SERANKING_API_KEY` atomically to `~/.config/agent-seo/seranking.json`
(mode `0600` on Unix; restricted to your Windows user SID via `icacls` on
Windows). Credentials are kept out of harness settings files.

- It copies `SKILL.md` into
  `~/.agents/skills/seo-seranking/` with its launcher path rewritten for
  that root and installs `seranking_auth.py` and `seranking_api.py`.
- Set `AGENT_SEO_PROFILE_DIR` to use a different config directory.
- Setting the `SERANKING_API_KEY` environment variable overrides the
  config file.

## Get an API key

https://seranking.com/api.html: pricing is credit-based and only successful
responses are billed. Per the Data API docs
(https://seranking.com/api/data/getting-started/), an AI search time series
costs 800 credits per engine and the AI search leaderboard 7,500 per request.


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
"$HOME/.agents/skills/seo/scripts/agent-seo" run --extension seranking seranking_auth.py --status
```

Expected JSON output: `{"configured": true, "source": "config"}` (or
`"env"` when `SERANKING_API_KEY` is set in the environment).

Then make one real request. The helper reads the key itself, sends it only
to the vendor's API host, and prints the JSON response (never the key):

```bash
"$HOME/.agents/skills/seo/scripts/agent-seo" run --extension seranking seranking_api.py GET /v1/account/subscription
```

It exits with code 2 and "no SE Ranking API key is configured" when the
installer has not been run.

Then test the skill:

```
/seo seranking ai-visibility "Agent SEO"
```

Expected output: the AI search figures SE Ranking returns per engine
(AI Overviews, ChatGPT, Gemini, AI Mode), after the skill has stated the
credit cost and you have agreed to it.

## Rotate key

Re-run the installer; it overwrites `SERANKING_API_KEY` in
`~/.config/agent-seo/seranking.json` atomically (`tempfile` + `replace`)
without touching other settings.

## Uninstall

```bash
./extensions/seranking/uninstall.sh
```

`uninstall.sh` removes `~/.config/agent-seo/seranking.json` and the skill copies
in the selected harness skills root (`--harness`).

PowerShell manual removal (default skills root shown):

```powershell
Remove-Item -Recurse -Force "$HOME\.agents\skills\seo-seranking" -ErrorAction SilentlyContinue
Remove-Item -Recurse -Force "$HOME\.agents\skills\seo\extensions\seranking" -ErrorAction SilentlyContinue
Remove-Item -Force "$HOME\.config\agent-seo\seranking.json" -ErrorAction SilentlyContinue
```

