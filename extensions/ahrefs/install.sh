#!/usr/bin/env bash
# Agent SEO: Ahrefs extension installer.
#
# Wires the official @ahrefs/mcp server into the selected harness MCP config
# and copies the seo-ahrefs mirror skill into its skills root (default ~/.agents/skills).
#
# Prereq: an Ahrefs API token. Get one at https://ahrefs.com/api.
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
    # MCP servers go to the harness config (claude: ~/.claude.json, cursor:
    # ~/.cursor/mcp.json, gemini: ~/.gemini/settings.json, others: the portable
    # ~/.config/agent-seo/mcp.json, mirrored into ~/.codex/config.toml for codex).
    MCP_CONFIG_JSON="$(python3 "${HARNESS_PY}" --plain mcp-path --harness "${HARNESS}")" || exit 1

    echo "════════════════════════════════════════"
    echo "║   Agent SEO: Ahrefs extension       ║"
    echo "════════════════════════════════════════"

    command -v python3 >/dev/null 2>&1 || {
        echo "✗ Python 3 required."; exit 1;
    }
    command -v node >/dev/null 2>&1 || {
        echo "✗ Node.js 22+ required."; exit 1;
    }
    NODE_VERSION=$(node -v | sed 's/v//' | cut -d. -f1)
    if [ "${NODE_VERSION}" -lt 22 ]; then
        echo "✗ Node.js 22+ required (found v${NODE_VERSION})."
        echo "  Update: https://nodejs.org/"
        exit 1
    fi
    command -v npx >/dev/null 2>&1 || {
        echo "✗ Node 22+ / npx required."; exit 1;
    }

    if [ ! -d "${SKILL_DIR}/seo" ]; then
        echo "✗ agent-seo base skills are not installed in ${SKILL_DIR}."
        echo "  Install it first:"
        echo "    git clone --depth 1 --branch v2.7.1 https://github.com/benih-dev/agent-seo.git"
        echo "    bash agent-seo/install.sh"
        exit 1
    fi

    # Locate this script's directory so the call works from any working directory.
    SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"

    read -rsp "Ahrefs API token: " AHREFS_TOKEN
    echo
    if [ -z "${AHREFS_TOKEN}" ]; then
        echo "✗ No token provided."; exit 1;
    fi

    # Pre-warm the package so the first MCP invocation isn't slow.
    echo "→ Pre-warming @ahrefs/mcp..."
    npx --yes --package=@ahrefs/mcp@0.0.11 mcp --help >/dev/null 2>&1 || true

    mkdir -p "${SKILL_DIR}/seo-ahrefs"
    sed -e "s#\$HOME/.agents/skills/#${SKILLS_ROOT_ESC}#g" \
        "${SOURCE_DIR}/skills/seo-ahrefs/SKILL.md" > "${SKILL_DIR}/seo-ahrefs/SKILL.md"
    echo "✓ Installed skill: ${SKILL_DIR}/seo-ahrefs/SKILL.md"

    # Merge MCP config into the harness MCP file atomically.
    mkdir -p "$(dirname "${MCP_CONFIG_JSON}")"
    AGENT_SEO_SECRET="${AHREFS_TOKEN}" python3 - "${MCP_CONFIG_JSON}" <<'PY'
import json
import os
import sys
import tempfile

# The token arrives in the environment, not argv: argv is visible to other
# local users through ps, the environment is not.
path, token = sys.argv[1], os.environ["AGENT_SEO_SECRET"]
data = {}
if os.path.exists(path):
    try:
        with open(path) as fh:
            data = json.load(fh)
    except json.JSONDecodeError:
        sys.exit(f"✗ {path} is not valid JSON. Nothing was changed; fix it and rerun.")
data.setdefault("mcpServers", {})["ahrefs"] = {
    "command": "npx",
    "args": ["--yes", "--package=@ahrefs/mcp@0.0.11", "mcp"],
    "env": {"AHREFS_API_TOKEN": token},
}
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path) or ".",
                          prefix=".settings.", suffix=".json")
try:
    with os.fdopen(fd, "w") as fh:
        json.dump(data, fh, indent=2)
    os.chmod(tmp, 0o600)
    os.replace(tmp, path)
except BaseException:
    try:
        os.unlink(tmp)
    except OSError:
        pass
    raise
print(f"✓ Wrote mcpServers.ahrefs to {path}")
PY

    if [ "${HARNESS}" = "codex" ]; then
        python3 "${HARNESS_PY}" codex-sync --name ahrefs >/dev/null \
            && echo "✓ Mirrored ahrefs into the Codex config (\$CODEX_HOME/config.toml)"
    fi

    echo
    echo "Done. Start a new agent session and ask for:"
    echo "  seo ahrefs metrics https://example.com"
    echo
    echo "Full docs: extensions/ahrefs/docs/AHREFS-SETUP.md"
}

main "$@"
