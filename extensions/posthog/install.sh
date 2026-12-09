#!/usr/bin/env bash
# Agent SEO: PostHog extension installer.
#
# Plugin installs already ship the skill (skills/seo-posthog) and the agent
# (agents/seo-posthog.md), so only the MCP server is registered there. Manual
# installs (~/.agents/skills/seo) also get the skill and agent copied. Data
# comes from the PostHog MCP server, so no credential is collected or stored
# here.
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
    AGENTS_DIR="${SKILLS_ROOT}/seo/agents"

    echo "════════════════════════════════════════"
    echo "║ Agent SEO - PostHog extension      ║"
    echo "════════════════════════════════════════"

    SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"

    if [ ! -d "${SKILL_DIR}/seo" ]; then
        echo "✗ agent-seo is not installed in ${SKILL_DIR}."
        echo "  Run ./install.sh --harness ${HARNESS} from the repository root, then rerun this installer."
        exit 1
    fi

    mkdir -p "${SKILL_DIR}/seo-posthog"
    cp "${SOURCE_DIR}/skills/seo-posthog/SKILL.md" "${SKILL_DIR}/seo-posthog/SKILL.md"
    echo "✓ Installed skill: ${SKILL_DIR}/seo-posthog/SKILL.md"

    mkdir -p "${AGENTS_DIR}"
    cp "${SOURCE_DIR}/agents/seo-posthog.md" "${AGENTS_DIR}/seo-posthog.md"
    echo "✓ Installed agent: ${AGENTS_DIR}/seo-posthog.md"

    echo
    REPLY=""
    read -rp "Register the PostHog MCP server (https://mcp.posthog.com/mcp) for ${HARNESS}? [y/N]: " REPLY || REPLY=""
    if [[ "${REPLY}" =~ ^[Yy]$ ]]; then
        if python3 "${HARNESS_PY}" mcp-add-http --harness "${HARNESS}" --name posthog --url https://mcp.posthog.com/mcp; then
            echo "✓ MCP server registered. Authenticate it from your agent's MCP settings on first use."
        else
            echo "! Could not register the MCP server. See extensions/posthog/docs/POSTHOG-SETUP.md"
        fi
    fi
    echo
    echo "Use read-only PostHog access when you authenticate (see the setup doc)."
    echo "Done. Verify from your agent with: seo posthog check"
    echo "Full docs: extensions/posthog/docs/POSTHOG-SETUP.md"
}
main "$@"
