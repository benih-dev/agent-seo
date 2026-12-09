#!/usr/bin/env bash
# Agent SEO uninstaller (Unix / macOS / Linux)
#
# Removes the orchestrator skill (seo), every seo-* skill, and the specialist
# agent briefs from each selected skills root. Uses glob enumeration so new
# skills are cleaned up without a new uninstaller.
#
# Usage:
#   bash uninstall.sh                         # ~/.agents/skills
#   bash uninstall.sh --harness claude,codex  # every root the installer used
#   bash uninstall.sh --dir ./.agents/skills  # project-local install
set -euo pipefail

harness_root() {
    case "$1" in
        agents|generic|codex|devin|gemini|opencode) printf '%s\n' "${HOME}/.agents/skills" ;;
        claude|claude-code) printf '%s\n' "${HOME}/.claude/skills" ;;
        cursor) printf '%s\n' "${HOME}/.cursor/skills" ;;
        *) echo "✗ Unknown harness: $1 (use agents, codex, devin, gemini, opencode, claude, cursor)" >&2; return 1 ;;
    esac
}

remove_path() {
    local path="$1"
    if [ -L "${path}" ]; then
        rm -f "${path}"
    elif [ -d "${path}" ]; then
        rm -rf "${path}"
    elif [ -f "${path}" ]; then
        rm -f "${path}"
    else
        return 1
    fi
    echo "  Removed: ${path}"
}

main() {
    local harnesses="${AGENT_SEO_HARNESS:-agents}" dir="${AGENT_SEO_SKILLS_DIR:-}"
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --harness) harnesses="${2:?--harness needs a value}"; shift 2 ;;
            --harness=*) harnesses="${1#*=}"; shift ;;
            --dir) dir="${2:?--dir needs a value}"; shift 2 ;;
            --dir=*) dir="${1#*=}"; shift ;;
            -h|--help) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; return 0 ;;
            *) echo "✗ Unknown option: $1" >&2; return 2 ;;
        esac
    done

    local roots=() claude_agents=0 harness root
    [ -n "${dir}" ] && roots+=("${dir}")
    IFS=',' read -r -a harness_list <<< "${harnesses}"
    for harness in "${harness_list[@]}"; do
        [ -n "${harness}" ] || continue
        root=$(harness_root "${harness}")
        case "${harness}" in claude|claude-code) claude_agents=1 ;; esac
        [ -n "${dir}" ] || roots+=("${root}")
    done

    echo "→ Uninstalling Agent SEO..."
    local removed=0 path
    shopt -s nullglob
    for root in "${roots[@]}"; do
        for path in "${root}/seo" "${root}"/seo-*; do
            remove_path "${path}" && removed=$((removed + 1))
        done
    done
    if [ "${claude_agents}" -eq 1 ]; then
        for path in "${HOME}/.claude/agents"/seo-*.md; do
            remove_path "${path}" && removed=$((removed + 1))
        done
    fi
    shopt -u nullglob

    if [ "${removed}" -eq 0 ]; then
        echo "  Nothing to remove in: ${roots[*]}"
        echo "  Pass the --harness or --dir you installed with."
        return 0
    fi
    echo "✓ Agent SEO uninstalled (${removed} entries). Profiles in ~/.config/agent-seo were kept."
}

main "$@"
