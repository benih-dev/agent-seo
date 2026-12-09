#!/usr/bin/env bash
# Agent SEO: Unlighthouse extension installer.
#
# Wraps the existing scripts/unlighthouse_run.py into a discoverable
# seo-unlighthouse skill. No API keys: Unlighthouse is fully local,
# MIT-licensed, runs on top of Lighthouse via npx.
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
    SEO_SKILL_DIR="${SKILL_DIR}/seo"

    echo "════════════════════════════════════════"
    echo "║   Agent SEO: Unlighthouse            ║"
    echo "════════════════════════════════════════"

    command -v python3 >/dev/null 2>&1 || { echo "✗ Python 3 required."; exit 1; }
    command -v node    >/dev/null 2>&1 || { echo "✗ Node.js 22+ required."; exit 1; }
    NODE_VERSION=$(node -v | sed 's/v//' | cut -d. -f1)
    if [ "${NODE_VERSION}" -lt 22 ]; then
        echo "✗ Node.js 22+ required (found v${NODE_VERSION})."
        echo "  Update: https://nodejs.org/"
        exit 1
    fi
    command -v npx     >/dev/null 2>&1 || { echo "✗ Node 22+ / npx required."; exit 1; }

    SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"
    [ ! -d "${SEO_SKILL_DIR}" ] && { echo "✗ agent-seo is not installed in ${SKILL_DIR}. Run ./install.sh --harness ${HARNESS} first."; exit 1; }

    echo "→ Pre-warming unlighthouse..."
    npx --yes --package=unlighthouse@0.13.5 unlighthouse-ci --help >/dev/null 2>&1 || true

    mkdir -p "${SKILL_DIR}/seo-unlighthouse"
    sed -e "s#\$HOME/.agents/skills/#${SKILLS_ROOT_ESC}#g" \
        "${SOURCE_DIR}/skills/seo-unlighthouse/SKILL.md" > "${SKILL_DIR}/seo-unlighthouse/SKILL.md"
    echo "✓ Installed skill: ${SKILL_DIR}/seo-unlighthouse"
    echo "Done. Try asking your agent: seo unlighthouse https://example.com"
}
main "$@"
