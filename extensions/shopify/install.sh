#!/usr/bin/env bash
# Agent SEO: Shopify Crawler Access extension installer.
#
# Copies the skill into the selected harness skills root (default ~/.agents/skills,
# --harness claude|cursor|...) with its launcher path rewritten to that root.
# The scripts it uses (shopify_env.py, shopify_crawl.py) ship with agent-seo
# already. No API keys: the crawl credential is minted in the merchant's Shopify
# admin and lives in a project-local .shopify-env (see docs/SHOPIFY-SETUP.md).
# On request the installer creates that file from the template with mode 0600;
# it never asks for, reads or prints a signature.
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

    echo "════════════════════════════════════════"
    echo "║   Agent SEO: Shopify Crawler Access  ║"
    echo "════════════════════════════════════════"

    SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"

    if [ ! -d "${SKILL_DIR}/seo" ]; then
        echo "✗ agent-seo is not installed in ${SKILL_DIR}."
        echo "  Run ./install.sh --harness ${HARNESS} from the repository root, then rerun this installer."
        exit 1
    fi

    # Same rewrite the main installer applies: instructions name the canonical
    # $HOME/.agents/skills/ root, which becomes the absolute skills root here.
    mkdir -p "${SKILL_DIR}/seo-shopify"
    sed -e "s#\$HOME/.agents/skills/#${SKILLS_ROOT_ESC}#g" \
        "${SOURCE_DIR}/skills/seo-shopify/SKILL.md" > "${SKILL_DIR}/seo-shopify/SKILL.md"
    echo "✓ Installed skill: ${SKILL_DIR}/seo-shopify/SKILL.md"

    # Optional: start .shopify-env from the template. It will hold a client
    # credential, so it is created owner-only and an existing file is kept.
    ENV_TARGET="${PWD}/.shopify-env"
    REPLY=""
    if [ -e "${ENV_TARGET}" ] || [ -L "${ENV_TARGET}" ]; then
        # A dangling symlink counts too: BSD cp would write through it.
        echo "✓ ${ENV_TARGET} already exists; left untouched."
    else
        echo
        echo "The signature belongs in .shopify-env, in the folder you run audits from."
        read -rp "Create ${ENV_TARGET} from the template now? [y/N]: " REPLY || REPLY=""
        if [[ "${REPLY}" =~ ^[Yy]$ ]]; then
            ( umask 077; cp "${SOURCE_DIR}/.shopify-env.example" "${ENV_TARGET}" )
            chmod 600 "${ENV_TARGET}"
            echo "✓ Created ${ENV_TARGET} (mode 0600, placeholders only). Keep it out of git."
        fi
    fi

    echo
    echo "Next: issue a Crawler Access signature in the Shopify admin and write it to"
    echo "      .shopify-env in your audit folder (template: ${SOURCE_DIR}/.shopify-env.example)."
    echo "Done. Start a new agent session so the skill loads, then try: seo shopify https://shop.example"
}
main "$@"
