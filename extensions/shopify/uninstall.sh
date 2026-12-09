#!/usr/bin/env bash
# Agent SEO: Shopify extension uninstaller.
# Usage: ./extensions/shopify/uninstall.sh [--harness agents|codex|devin|gemini|claude|cursor]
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
    EXT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"
    HARNESS_PY="${EXT_DIR}/../../scripts/agent_harness.py"
    [ -f "${HARNESS_PY}" ] || HARNESS_PY="${AGENT_SEO_SKILLS_DIR:-${HOME}/.agents/skills}/seo/scripts/agent_harness.py"
    [ -f "${HARNESS_PY}" ] || { echo "✗ agent-seo is not installed (scripts/agent_harness.py not found). Run ./install.sh first."; exit 1; }
    command -v python3 >/dev/null 2>&1 || { echo "✗ Python 3 required."; exit 1; }
    SKILLS_ROOT="$(python3 "${HARNESS_PY}" --plain skills-root --harness "${HARNESS}")" || exit 1
    CONFIG_DIR="${AGENT_SEO_PROFILE_DIR:-${HOME}/.config/agent-seo}"
    echo "→ Uninstalling the Shopify extension from ${SKILLS_ROOT}..."
    [ -d "${SKILLS_ROOT}/seo-shopify" ] && rm -rf "${SKILLS_ROOT}/seo-shopify" && echo "✓ Removed ${SKILLS_ROOT}/seo-shopify" || true
    echo "Your project's .shopify-env holds the credential and was not touched."
    echo "✓ Shopify extension uninstalled."
}

main "$@"
