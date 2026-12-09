#!/usr/bin/env bash
# Agent SEO: SE Ranking extension installer.
#
# Stores the SE Ranking API key in ~/.config/agent-seo/seranking.json
# (0600, atomic) rather than a harness settings file.
#
# Copies the skill into the selected harness skills root (default ~/.agents/skills,
# --harness claude|cursor|...) with its launcher path rewritten to that root.
#
# SE Ranking's strength for v2: AI Share-of-Voice tracking across
# ChatGPT, Gemini, Perplexity, AI Overviews, and AI Mode. The gap
# analysis ranks this as the highest-impact new extension because no
# other vendor offers a single MCP/API surface for all 5 AI platforms.
#
# Prereq: SE Ranking API key. Get one at https://seranking.com/api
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
    CONFIG_JSON="${CONFIG_DIR}/seranking.json"

    echo "════════════════════════════════════════"
    echo "║ Agent SEO: SE Ranking extension     ║"
    echo "════════════════════════════════════════"

    command -v python3 >/dev/null 2>&1 || { echo "✗ Python 3 required."; exit 1; }

    SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"

    if [ ! -d "${SKILL_DIR}/seo" ]; then
        echo "✗ agent-seo is not installed in ${SKILL_DIR}."
        echo "  Run ./install.sh --harness ${HARNESS} from the repository root, then rerun this installer."
        exit 1
    fi

    read -rsp "SE Ranking API key: " SR_KEY
    echo
    [ -z "${SR_KEY//[[:space:]]/}" ] && { echo "✗ No key provided."; exit 1; }

    # Same rewrite the main installer applies: instructions name the canonical
    # $HOME/.agents/skills/ root, which becomes the absolute skills root here.
    mkdir -p "${SKILL_DIR}/seo-seranking/scripts"
    mkdir -p "${SKILL_DIR}/seo/extensions/seranking/scripts"
    sed -e "s#\$HOME/.agents/skills/#${SKILLS_ROOT_ESC}#g" \
        "${SOURCE_DIR}/skills/seo-seranking/SKILL.md" > "${SKILL_DIR}/seo-seranking/SKILL.md"
    cp "${SOURCE_DIR}/scripts/seranking_auth.py" "${SKILL_DIR}/seo-seranking/scripts/seranking_auth.py"
    cp "${SOURCE_DIR}/scripts/seranking_api.py" "${SKILL_DIR}/seo-seranking/scripts/seranking_api.py"
    cp "${SOURCE_DIR}/scripts/seranking_auth.py" "${SKILL_DIR}/seo/extensions/seranking/scripts/seranking_auth.py"
    cp "${SOURCE_DIR}/scripts/seranking_api.py" "${SKILL_DIR}/seo/extensions/seranking/scripts/seranking_api.py"
    echo "✓ Installed skill: ${SKILL_DIR}/seo-seranking/SKILL.md"

    # Credentials go to ~/.config/agent-seo/seranking.json (0600, atomic),
    # never into a harness settings file. SERANKING_API_KEY env var still overrides.
    mkdir -p "$(dirname "${CONFIG_JSON}")"
    AGENT_SEO_SECRET="${SR_KEY}" python3 - "${CONFIG_JSON}" <<'PY'
import json, os, sys, tempfile

path = sys.argv[1]
key = os.environ.get("AGENT_SEO_SECRET", "").strip()
if not key:
    sys.exit("✗ No key provided.")
data = {}
if os.path.exists(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            data = json.load(fh)
    except json.JSONDecodeError:
        sys.exit(f"✗ {path} is not valid JSON. Nothing was changed; fix it and rerun.")
data["SERANKING_API_KEY"] = key
os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path) or ".", prefix=".seranking.", suffix=".json")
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
print(f"✓ Wrote SE Ranking credentials to {path} (0600)")
PY

    echo "Done. Credentials are stored in ${CONFIG_JSON} (SERANKING_API_KEY env var still overrides)."
    echo "Try asking your agent: seo seranking ai-visibility brandname"
    echo "Full docs: extensions/seranking/docs/SERANKING-SETUP.md"
}

main "$@"
