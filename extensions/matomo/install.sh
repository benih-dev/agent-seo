#!/usr/bin/env bash
# Agent SEO: Matomo extension installer.
#
# Self-hosted (or Matomo Cloud) Reporting API. Provides organic traffic,
# landing pages, device / country breakdowns, and referrer analysis as a
# GA4 alternative or complement.
#
# Prereq: a Matomo instance URL, an API token_auth, and (optionally) a
# default site ID.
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
    echo "║ Agent SEO - Matomo extension       ║"
    echo "════════════════════════════════════════"

    command -v python3 >/dev/null 2>&1 || { echo "✗ Python 3 required."; exit 1; }
    [ ! -d "${SKILL_DIR}/seo" ] && { echo "✗ agent-seo base not installed."; exit 1; }

    SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"
    REPO_ROOT="$(cd "${SOURCE_DIR}/../.." >/dev/null 2>&1 && pwd)"
    MATOMO_AUTH="${REPO_ROOT}/scripts/matomo_auth.py"

    read -rp "Matomo instance URL (e.g. https://analytics.example.com): " MATOMO_URL
    [ -z "${MATOMO_URL}" ] && { echo "✗ Matomo URL required."; exit 1; }

    # Every Matomo request goes through the SSRF guard, which refuses private
    # addresses unless they are named in AGENT_SEO_LOCAL_TARGETS. Tell the
    # user now, with the exact host:port, rather than at the first failed call.
    if [ -f "${MATOMO_AUTH}" ]; then
        HINT="$(python3 "${MATOMO_AUTH}" --local-target-hint "${MATOMO_URL}" 2>/dev/null || true)"
        if [ -n "${HINT}" ]; then
            echo
            echo "! ${MATOMO_URL} is on a private address."
            echo "  ${HINT}"
            echo
        fi
    fi

    read -rsp "Matomo API token_auth (32-char hex): " MATOMO_TOKEN
    echo
    [ -z "${MATOMO_TOKEN}" ] && { echo "✗ Matomo token_auth required."; exit 1; }

    read -rp "Default site ID (idSite, optional, e.g. 1): " MATOMO_SITE_ID
    echo

    mkdir -p "${SKILL_DIR}/seo-matomo"
    sed -e "s#\$HOME/.agents/skills/#${SKILLS_ROOT_ESC}#g" \
        "${SOURCE_DIR}/skills/seo-matomo/SKILL.md" > "${SKILL_DIR}/seo-matomo/SKILL.md"
    echo "✓ Installed skill: ${SKILL_DIR}/seo-matomo/SKILL.md"

    mkdir -p "${AGENTS_DIR}"
    sed -e "s#\$HOME/.agents/skills/#${SKILLS_ROOT_ESC}#g" \
        "${SOURCE_DIR}/agents/seo-matomo.md" > "${AGENTS_DIR}/seo-matomo.md"
    echo "✓ Installed agent: ${AGENTS_DIR}/seo-matomo.md"

    # Credentials go to matomo.json (0600, atomic) in ~/.config/agent-seo/,
    # or in $AGENT_SEO_PROFILE_DIR when it is set, not into a
    # harness settings file: those are general-purpose config files that tooling reads, prints, and syncs, and an API token has no
    # business in it. matomo_auth.py still falls back to the MATOMO_*
    # environment variables, which stays the right choice on a shared machine.
    [ -f "${MATOMO_AUTH}" ] || { echo "✗ ${MATOMO_AUTH} not found."; exit 1; }
    AGENT_SEO_SECRET="${MATOMO_TOKEN}" python3 - "${MATOMO_AUTH}" "${MATOMO_URL}" "${MATOMO_SITE_ID}" <<'PY'
import importlib.util, os, sys

# PowerShell 5.1 drops an empty string argument to a native command, so the
# optional site ID may simply not arrive. Tolerate that rather than crashing
# the installer after the token has already been typed.
args = sys.argv[1:]
auth_path, url = args[0], args[1]
site = args[2] if len(args) > 2 else ""
token = os.environ["AGENT_SEO_SECRET"]  # environment, not argv (ps)
spec = importlib.util.spec_from_file_location("matomo_auth", auth_path)
matomo_auth = importlib.util.module_from_spec(spec)
sys.modules["matomo_auth"] = matomo_auth
spec.loader.exec_module(matomo_auth)

matomo_auth.save_config({
    "matomo_url": url,
    "matomo_token": token,
    "matomo_site_id": site,
})
print("Wrote Matomo credentials to " + matomo_auth.CONFIG_PATH + " (0600)")
PY

    echo
    echo "Done. Verify with:"
    echo "  \"\$HOME/.agents/skills/seo/scripts/agent-seo\" run matomo_auth.py --check"
    echo "  \"\$HOME/.agents/skills/seo/scripts/agent-seo\" run matomo_report.py check --json"
    echo "MATOMO_URL / MATOMO_API_TOKEN / MATOMO_SITE_ID still override the file."
    echo "Full docs: extensions/matomo/docs/MATOMO-SETUP.md"
}
main "$@"