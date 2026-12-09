#!/usr/bin/env bash
# Agent SEO: Profound (LLM citation tracker) extension installer.
#
# Stores the Profound API key in ~/.config/agent-seo/profound.json
# (0600, atomic) rather than a harness settings file.
#
# Copies the skill into the selected harness skills root (default ~/.agents/skills,
# --harness claude|cursor|...) with its launcher path rewritten to that root.
#
# Profound tracks brand citation rates across major LLMs and exposes
# them as structured time-series. Pairs with seo-seranking (which
# samples mention rates) for triangulated AI visibility data.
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
    CONFIG_JSON="${CONFIG_DIR}/profound.json"

    echo "════════════════════════════════════════"
    echo "║   Agent SEO: Profound extension     ║"
    echo "════════════════════════════════════════"

    command -v python3 >/dev/null 2>&1 || { echo "✗ Python 3 required."; exit 1; }

    SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"

    if [ ! -d "${SKILL_DIR}/seo" ]; then
        echo "✗ agent-seo is not installed in ${SKILL_DIR}."
        echo "  Run ./install.sh --harness ${HARNESS} from the repository root, then rerun this installer."
        exit 1
    fi

    read -rsp "Profound API key: " PROFOUND_KEY
    echo
    [ -z "${PROFOUND_KEY//[[:space:]]/}" ] && { echo "✗ No key provided."; exit 1; }

    # Same rewrite the main installer applies: instructions name the canonical
    # $HOME/.agents/skills/ root, which becomes the absolute skills root here.
    mkdir -p "${SKILL_DIR}/seo-profound/scripts"
    mkdir -p "${SKILL_DIR}/seo/extensions/profound/scripts"
    sed -e "s#\$HOME/.agents/skills/#${SKILLS_ROOT_ESC}#g" \
        "${SOURCE_DIR}/skills/seo-profound/SKILL.md" > "${SKILL_DIR}/seo-profound/SKILL.md"
    cp "${SOURCE_DIR}/scripts/profound_auth.py" "${SKILL_DIR}/seo-profound/scripts/profound_auth.py"
    cp "${SOURCE_DIR}/scripts/profound_api.py" "${SKILL_DIR}/seo-profound/scripts/profound_api.py"
    cp "${SOURCE_DIR}/scripts/profound_auth.py" "${SKILL_DIR}/seo/extensions/profound/scripts/profound_auth.py"
    cp "${SOURCE_DIR}/scripts/profound_api.py" "${SKILL_DIR}/seo/extensions/profound/scripts/profound_api.py"
    echo "✓ Installed skill: ${SKILL_DIR}/seo-profound/SKILL.md"

    # Credentials go to ~/.config/agent-seo/profound.json (0600, atomic),
    # never into a harness settings file. PROFOUND_API_KEY env var still overrides.
    mkdir -p "$(dirname "${CONFIG_JSON}")"
    AGENT_SEO_SECRET="${PROFOUND_KEY}" python3 - "${CONFIG_JSON}" <<'PY'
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
data["PROFOUND_API_KEY"] = key
os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path) or ".", prefix=".profound.", suffix=".json")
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
print(f"✓ Wrote Profound credentials to {path} (0600)")
PY

    echo "Done. Credentials are stored in ${CONFIG_JSON} (PROFOUND_API_KEY env var still overrides)."
    echo "Try asking your agent: seo profound citations brandname"
}
main "$@"
