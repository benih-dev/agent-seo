#!/usr/bin/env bash
# Agent SEO: Shopify Crawler Access extension installer.
#
# Plugin installs already ship the skill (skills/seo-shopify), so nothing is
# copied there. Manual installs (~/.agents/skills/seo) get the skill copied with
# its launcher path rewritten, because they have no ${CLAUDE_PLUGIN_ROOT}.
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
    command -v python3 >/dev/null 2>&1 || { echo "✗ Python 3 required."; exit 1; }
    SKILLS_ROOT="$(python3 "${HARNESS_PY}" --plain skills-root --harness "${HARNESS}")" || exit 1
    SKILLS_ROOT_ESC=$(printf '%s' "${SKILLS_ROOT}/" | sed 's/[#&\\]/\\&/g')
    SKILL_DIR="${SKILLS_ROOT}"

    echo "════════════════════════════════════════"
    echo "║   Agent SEO: Shopify Crawler Access  ║"
    echo "════════════════════════════════════════"

    SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"

    # Support both manual (~/.agents/skills/seo) and plugin installs
    # (${CLAUDE_PLUGIN_ROOT}, this checkout, or ~/.claude/plugins/cache/...).
    # A plugin install never populates ~/.agents/skills/seo, so that check alone
    # would always abort; check the plugin locations too before failing.
    INSTALL_MODE=""
    PLUGIN_ROOT=""
    if [ -d "${SKILL_DIR}/seo" ]; then
        INSTALL_MODE="manual"
    elif [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] && [ -d "$HOME/.agents/skills/seo" ]; then
        INSTALL_MODE="plugin"; PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT}"
    else
        _OWN_ROOT="$(cd "${SOURCE_DIR}/../.." >/dev/null 2>&1 && pwd || true)"
        if [ -n "${_OWN_ROOT}" ] && [ -d "${_OWN_ROOT}/skills/seo" ] && [ -f "${_OWN_ROOT}/.claude-plugin/plugin.json" ]; then
            INSTALL_MODE="plugin"; PLUGIN_ROOT="${_OWN_ROOT}"
        else
            _GLOB_MATCH=$(ls -d "${HOME}/.claude/plugins/cache/"*/agent-seo/*/skills/seo 2>/dev/null | tail -n1 || true)
            if [ -n "${_GLOB_MATCH}" ] && [ -d "${_GLOB_MATCH}" ]; then
                INSTALL_MODE="plugin"; PLUGIN_ROOT="$(cd "${_GLOB_MATCH}/../.." >/dev/null 2>&1 && pwd)"
            fi
        fi
    fi
    if [ -z "${INSTALL_MODE}" ]; then
        echo "✗ agent-seo base not installed (no plugin install and no ~/.agents/skills/seo)."
        exit 1
    fi

    if [ "${INSTALL_MODE}" = "plugin" ]; then
        echo "✓ agent-seo plugin detected: the seo-shopify skill ships with it, nothing to copy."
        if [ ! -f "${PLUGIN_ROOT}/skills/seo-shopify/SKILL.md" ]; then
            echo "! This plugin version does not ship the seo-shopify skill yet."
            echo "  Update the agent-seo plugin, then /seo shopify will load."
        fi
    fi

    if [ "${INSTALL_MODE}" = "manual" ]; then
        # Same rewrite the main installer applies: a copied personal skill has
        # no ${CLAUDE_PLUGIN_ROOT}, so the launcher token becomes the absolute
        # manual-install path. In a basic regular expression "$" is literal
        # unless it ends the expression, so the token needs no escaping.
        mkdir -p "${SKILL_DIR}/seo-shopify"
        sed -e "s#\$HOME/.agents/skills/#${SKILLS_ROOT_ESC}#g" \
            "${SOURCE_DIR}/skills/seo-shopify/SKILL.md" > "${SKILL_DIR}/seo-shopify/SKILL.md"
        echo "✓ Installed skill: ${SKILL_DIR}/seo-shopify/SKILL.md"
    fi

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
    if [ "${INSTALL_MODE}" = "plugin" ]; then
        echo "Done. Try: /seo shopify https://shop.example"
    else
        echo "Done. Restart Claude Code so the skill loads, then try: /seo shopify https://shop.example"
    fi
}
main "$@"
