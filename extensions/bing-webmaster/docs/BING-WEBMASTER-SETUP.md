# Bing Webmaster Tools + IndexNow extension setup

## What this gives you

1. **Bing Webmaster Tools API**: inbound links, crawl stats, search
   keywords, and competitor link comparison via
   `"$HOME/.agents/skills/seo/scripts/agent-seo" run bing_webmaster.py` (already shipped with agent-seo).
2. **IndexNow URL submission** for Amazon, Bing, Naver, Seznam.cz,
   Yandex, and Yep via `"$HOME/.agents/skills/seo/scripts/agent-seo" run indexnow_submit.py`.
3. A unified `seo-bing` skill that routes the right command at the
   right script.

## Install

```bash
./extensions/bing-webmaster/install.sh
.\extensions\bing-webmaster\install.ps1
```

The `seo-bing` skill ships with the agent-seo plugin, so on a plugin install
the installer only stores your keys; run it from the plugin or repository
folder. On a manual install (`~/.agents/skills/seo`) it also copies the skill
with its launcher path set for that layout.

You'll be prompted for:

- Bing Webmaster Tools API key (https://www.bing.com/webmasters/api)
- IndexNow host key (any random 32+ char string)
- IndexNow keyLocation URL (must serve the key file at that URL)

Both groups can be left blank if you only want one. The installer writes
only the credentials you provide atomically to
`~/.config/agent-seo/bing-webmaster.json` (mode `0600` on Unix; restricted
to your Windows user SID via `icacls` on Windows), never into a
harness settings file. Set `AGENT_SEO_PROFILE_DIR` to use a different
config directory. Environment variables (`BING_WEBMASTER_API_KEY`,
`INDEXNOW_KEY`, and `INDEXNOW_KEY_LOCATION`) still override the file when set.

## IndexNow setup checklist

1. Generate a key: `openssl rand -hex 32`
2. Save the key to a file at the **root** of your site, named `<key>.txt`,
   served at `https://example.com/<key>.txt`. The file body is the key.
3. Run:
   ```
   /seo bing verify-indexnow
   ```
   The verifier fetches your keyLocation URL and confirms the body
   matches the key, the #1 onboarding mistake.

## Microsoft Copilot citation

Microsoft Copilot pulls citations from the Bing index. Pages that
aren't in Bing aren't citable. IndexNow notifies participating
engines about changed URLs and can speed discovery, but it does not
guarantee indexing speed.

## Uninstall

```bash
./extensions/bing-webmaster/uninstall.sh
```

`uninstall.sh` removes `~/.config/agent-seo/bing-webmaster.json` and the
copied skill from the selected harness skills root (`--harness`).

PowerShell manual removal (default skills root shown):
```powershell
Remove-Item -Recurse -Force "$HOME\.agents\skills\seo-bing" -ErrorAction SilentlyContinue
Remove-Item -Force "$HOME\.config\agent-seo\bing-webmaster.json" -ErrorAction SilentlyContinue
```
