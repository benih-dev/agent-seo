#!/usr/bin/env bash
# Agent SEO: Bing Webmaster + IndexNow extension installer.
#
# Stores the Bing Webmaster Tools API key + IndexNow host key in
# ~/.config/agent-seo/bing-webmaster.json (0600, atomic) for the seo-bing
# skill, which wraps scripts/bing_webmaster.py and scripts/indexnow_submit.py.
# Credentials are kept out of harness settings files.
#
# Copies the skill into the selected harness skills root (default ~/.agents/skills,
# --harness claude|cursor|...) with its launcher path rewritten to that root.
#
# Microsoft Copilot citations are fed by the Bing index, making this the
# canonical extension for "AI search visibility outside Google".
set -euo pipefail

main() {
    HARNESS="${AGENT_SEO_HARNESS:-agents}"
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --harness) HARNESS="${2:?--harness needs a value}"; shift 2 ;;
            --harness=*) HARNESS="${1#*=}"; shift ;;
            *) echo "✗ Unknown option: $1 (use --harness NAME)" >&2; exit 2 ;;
        esac
    done
    # Harness locations (skills root, MCP config) come from one shared module.
    EXT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"
    HARNESS_PY="${EXT_DIR}/../../scripts/agent_harness.py"
    [ -f "${HARNESS_PY}" ] || HARNESS_PY="${AGENT_SEO_SKILLS_DIR:-${HOME}/.agents/skills}/seo/scripts/agent_harness.py"
    [ -f "${HARNESS_PY}" ] || { echo "✗ agent-seo is not installed (scripts/agent_harness.py not found). Run ./install.sh first."; exit 1; }
    command -v python3 >/dev/null 2>&1 || { echo "✗ Python 3 required."; exit 1; }
    SKILLS_ROOT="$(python3 "${HARNESS_PY}" --plain skills-root --harness "${HARNESS}")" || exit 1
    SKILLS_ROOT_ESC=$(printf '%s' "${SKILLS_ROOT}/" | sed 's/[#&\\]/\\&/g')
    SKILL_DIR="${SKILLS_ROOT}"
    CONFIG_DIR="${AGENT_SEO_PROFILE_DIR:-${HOME}/.config/agent-seo}"
    CONFIG_JSON="${CONFIG_DIR}/bing-webmaster.json"

    echo "════════════════════════════════════════"
    echo "║ Agent SEO: Bing Webmaster + IndexNow ║"
    echo "════════════════════════════════════════"

    command -v python3 >/dev/null 2>&1 || { echo "✗ Python 3 required."; exit 1; }

    SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"

    if [ ! -d "${SKILL_DIR}/seo" ]; then
        echo "✗ agent-seo is not installed in ${SKILL_DIR}."
        echo "  Run ./install.sh --harness ${HARNESS} from the repository root, then rerun this installer."
        exit 1
    fi

    read -rsp "Bing Webmaster Tools API key (https://www.bing.com/webmasters/api): " BING_KEY
    echo
    read -rp  "IndexNow host key (32+ chars, you'll publish this at /<key>.txt): " INDEXNOW_KEY
    read -rp  "IndexNow keyLocation URL (https://example.com/<key>.txt): " INDEXNOW_LOC

    [ -z "${BING_KEY}" ] && [ -z "${INDEXNOW_KEY}" ] && {
        echo "✗ Provide at least one of: Bing API key, IndexNow key."; exit 1;
    }

    # Same rewrite the main installer applies: instructions name the canonical
    # $HOME/.agents/skills/ root, which becomes the absolute skills root here.
    mkdir -p "${SKILL_DIR}/seo-bing"
    sed -e "s#\$HOME/.agents/skills/#${SKILLS_ROOT_ESC}#g" \
        "${SOURCE_DIR}/skills/seo-bing/SKILL.md" > "${SKILL_DIR}/seo-bing/SKILL.md"
    echo "✓ Installed skill: ${SKILL_DIR}/seo-bing/SKILL.md"

    # Credentials go to ~/.config/agent-seo/bing-webmaster.json (0600, atomic)
    # rather than a harness settings file. Env vars BING_WEBMASTER_API_KEY,
    # INDEXNOW_KEY, and INDEXNOW_KEY_LOCATION still take precedence when set.
    mkdir -p "$(dirname "${CONFIG_JSON}")"

    AGENT_SEO_SECRET="${BING_KEY}" AGENT_SEO_INDEXNOW_KEY="${INDEXNOW_KEY}" python3 - "${CONFIG_JSON}" "${INDEXNOW_LOC}" <<'PY'
import json, os, sys, tempfile

path = sys.argv[1]
idx_loc = sys.argv[2] if len(sys.argv) > 2 else ""
bing = os.environ.get("AGENT_SEO_SECRET", "")
idx_key = os.environ.get("AGENT_SEO_INDEXNOW_KEY", "")
data = {}
if os.path.exists(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            data = json.load(fh)
    except json.JSONDecodeError:
        sys.exit(f"✗ {path} is not valid JSON. Nothing was changed; fix it and rerun.")
if bing:
    data["BING_WEBMASTER_API_KEY"] = bing
if idx_key:
    data["INDEXNOW_KEY"] = idx_key
if idx_loc:
    data["INDEXNOW_KEY_LOCATION"] = idx_loc
os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path) or ".", prefix=".bing-webmaster.", suffix=".json")
try:
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        json.dump(data, fh, indent=2)
    os.chmod(tmp, 0o600)
    os.replace(tmp, path)
except BaseException:
    try:
        os.unlink(tmp)
    except OSError:
        pass
    raise
print(f"✓ Wrote Bing + IndexNow credentials to {path} (0600)")
PY

    echo
    echo "Done. Credentials are stored in ${CONFIG_JSON} (env vars override the file)."
    echo "Verify that your IndexNow key is published:"
    echo "  ask your agent: seo bing verify-indexnow --host example.com"
}
main "$@"
