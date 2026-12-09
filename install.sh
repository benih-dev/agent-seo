#!/usr/bin/env bash
set -euo pipefail

# Agent SEO Installer
#
# Installs the Agent Skills suite for any harness that reads SKILL.md folders:
#   agents (default)  ~/.agents/skills   Codex, Devin, Gemini CLI, OpenCode, Cursor, generic
#   codex | devin | gemini | opencode     aliases of "agents"
#   claude            ~/.claude/skills   (+ ~/.claude/agents for the specialist agents)
#   cursor            ~/.cursor/skills
#
# Usage:
#   bash install.sh                               # ~/.agents/skills
#   bash install.sh --harness claude,codex        # copy once, link into the others
#   bash install.sh --dir ./.agents/skills        # project-local install
#   AGENT_SEO_HARNESS=cursor bash install.sh
#
# Run from a checkout to install that checkout; otherwise the pinned release
# tag is downloaded. Everything is wrapped in main() so a truncated download
# never executes partially.

usage() {
    sed -n '4,18p' "$0" 2>/dev/null | sed 's/^# \{0,1\}//'
}

harness_root() {
    case "$1" in
        agents|generic|codex|devin|gemini|opencode) printf '%s\n' "${HOME}/.agents/skills" ;;
        claude|claude-code) printf '%s\n' "${HOME}/.claude/skills" ;;
        cursor) printf '%s\n' "${HOME}/.cursor/skills" ;;
        *) echo "✗ Unknown harness: $1 (use agents, codex, devin, gemini, opencode, claude, cursor)" >&2; return 1 ;;
    esac
}

main() {
    HARNESSES="${AGENT_SEO_HARNESS:-agents}"
    SKILLS_ROOT="${AGENT_SEO_SKILLS_DIR:-}"
    SOURCE_DIR="${AGENT_SEO_SOURCE:-}"
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --harness) HARNESSES="${2:?--harness needs a value}"; shift 2 ;;
            --harness=*) HARNESSES="${1#*=}"; shift ;;
            --dir) SKILLS_ROOT="${2:?--dir needs a value}"; shift 2 ;;
            --dir=*) SKILLS_ROOT="${1#*=}"; shift ;;
            --source) SOURCE_DIR="${2:?--source needs a value}"; shift 2 ;;
            --source=*) SOURCE_DIR="${1#*=}"; shift ;;
            -h|--help) usage; return 0 ;;
            *) echo "✗ Unknown option: $1" >&2; usage; return 2 ;;
        esac
    done

    # Resolve every harness root up front so a typo fails before anything is copied.
    LINK_ROOTS=()
    IFS=',' read -r -a harness_list <<< "${HARNESSES}"
    CLAUDE_AGENTS=0
    for harness in "${harness_list[@]}"; do
        [ -n "${harness}" ] || continue
        root=$(harness_root "${harness}")
        case "${harness}" in claude|claude-code) CLAUDE_AGENTS=1 ;; esac
        if [ -z "${SKILLS_ROOT}" ]; then
            SKILLS_ROOT="${root}"
        elif [ "${root}" != "${SKILLS_ROOT}" ]; then
            LINK_ROOTS+=("${root}")
        fi
    done
    [ -n "${SKILLS_ROOT}" ] || SKILLS_ROOT="${HOME}/.agents/skills"
    mkdir -p "${SKILLS_ROOT}"
    SKILLS_ROOT=$(cd "${SKILLS_ROOT}" && pwd -P)

    SKILL_DIR="${SKILLS_ROOT}/seo"
    AGENT_DIR="${SKILL_DIR}/agents"
    REPO_URL="https://github.com/benih-dev/agent-seo"
    # Pin to a specific release tag to prevent silent updates from main.
    # This default MUST be bumped on every release. CI guard
    # (tests/test_manifest_consistency.py) enforces this matches agent-seo.json.
    # Override: AGENT_SEO_TAG=main bash install.sh
    REPO_TAG="${AGENT_SEO_TAG:-v2.7.1}"

    echo "════════════════════════════════════════"
    echo "║   Agent SEO - Installer              ║"
    echo "║   SEO skills for any coding agent    ║"
    echo "════════════════════════════════════════"
    echo ""

    # The runtime launcher performs cross-platform Python resolution and
    # validates the minimum supported version.
    mkdir -p "${SKILL_DIR}" "${AGENT_DIR}"

    TEMP_DIR=$(mktemp -d)
    cleanup() { rm -rf -- "${TEMP_DIR}"; }
    trap cleanup EXIT

    if [ -z "${SOURCE_DIR}" ]; then
        script_dir=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd -P || true)
        if [ -n "${script_dir}" ] && [ -f "${script_dir}/skills/seo/SKILL.md" ] && [ -f "${script_dir}/scripts/agent-seo" ]; then
            SOURCE_DIR="${script_dir}"
        fi
    fi
    if [ -n "${SOURCE_DIR}" ]; then
        echo "→ Installing from ${SOURCE_DIR}"
        mkdir -p "${TEMP_DIR}/agent-seo"
        (cd "${SOURCE_DIR}" && tar --exclude=.git --exclude=.venv --exclude=.venv-test --exclude=__pycache__ -cf - .) \
            | (cd "${TEMP_DIR}/agent-seo" && tar -xf -)
    else
        command -v git >/dev/null 2>&1 || { echo "✗ Git is required but not installed."; exit 1; }
        echo "↓ Downloading Agent SEO (${REPO_TAG})..."
        git clone --depth 1 --branch "${REPO_TAG}" "${REPO_URL}" "${TEMP_DIR}/agent-seo" 2>/dev/null
    fi

    echo "→ Installing skills into ${SKILLS_ROOT}..."
    cp -r "${TEMP_DIR}/agent-seo/skills/seo/"* "${SKILL_DIR}/"

    # Copy sub-skills
    if [ -d "${TEMP_DIR}/agent-seo/skills" ]; then
        for skill_dir in "${TEMP_DIR}/agent-seo/skills"/*/; do
            skill_name=$(basename "${skill_dir}")
            target="${SKILLS_ROOT}/${skill_name}"
            mkdir -p "${target}"
            cp -r "${skill_dir}"* "${target}/"
        done
    fi

    # Copy schema templates
    if [ -d "${TEMP_DIR}/agent-seo/schema" ]; then
        mkdir -p "${SKILL_DIR}/schema"
        cp -r "${TEMP_DIR}/agent-seo/schema/"* "${SKILL_DIR}/schema/"
    fi

    # Copy deterministic data files consumed by bundled scripts such as
    # seo_updates.py. Keep the repository-relative data/ layout intact.
    if [ -d "${TEMP_DIR}/agent-seo/data" ]; then
        mkdir -p "${SKILL_DIR}/data"
        cp -r "${TEMP_DIR}/agent-seo/data/"* "${SKILL_DIR}/data/"
    fi

    # Copy reference docs
    if [ -d "${TEMP_DIR}/agent-seo/pdf" ]; then
        mkdir -p "${SKILL_DIR}/pdf"
        cp -r "${TEMP_DIR}/agent-seo/pdf/"* "${SKILL_DIR}/pdf/"
    fi

    # Specialist agent briefs live beside the orchestrator skill so every
    # harness can read them; Claude Code additionally gets them as subagents.
    echo "→ Installing specialist agents..."
    cp -r "${TEMP_DIR}/agent-seo/agents/"*.md "${AGENT_DIR}/" 2>/dev/null || true

    # Copy shared scripts
    if [ -d "${TEMP_DIR}/agent-seo/scripts" ]; then
        mkdir -p "${SKILL_DIR}/scripts"
        cp -r "${TEMP_DIR}/agent-seo/scripts/"* "${SKILL_DIR}/scripts/"
    fi

    # Copy the stable runtime launcher. It resolves runtime.py as a sibling, so
    # the installed layout matches the repository layout.
    if [ -f "${TEMP_DIR}/agent-seo/scripts/agent-seo" ]; then
        mkdir -p "${SKILL_DIR}/scripts"
        cp "${TEMP_DIR}/agent-seo/scripts/agent-seo" "${SKILL_DIR}/scripts/agent-seo"
        chmod +x "${SKILL_DIR}/scripts/agent-seo"
    fi

    # Copy optional guard hooks (Claude Code hook protocol; see docs/HOOKS.md)
    if [ -d "${TEMP_DIR}/agent-seo/hooks" ]; then
        mkdir -p "${SKILL_DIR}/hooks"
        cp -r "${TEMP_DIR}/agent-seo/hooks/"* "${SKILL_DIR}/hooks/"
        chmod +x "${SKILL_DIR}/hooks/"*.sh 2>/dev/null || true
        chmod +x "${SKILL_DIR}/hooks/"*.py 2>/dev/null || true
    fi

    # Copy extensions (optional add-ons: dataforseo, banana)
    if [ -d "${TEMP_DIR}/agent-seo/extensions" ]; then
        echo "=> Installing extensions..."
        for ext_dir in "${TEMP_DIR}/agent-seo/extensions"/*/; do
            [ -d "${ext_dir}" ] || continue
            ext_name=$(basename "${ext_dir}")
            # Extension skills
            if [ -d "${ext_dir}skills" ]; then
                for ext_skill in "${ext_dir}skills"/*/; do
                    [ -d "${ext_skill}" ] || continue
                    ext_skill_name=$(basename "${ext_skill}")
                    target="${SKILLS_ROOT}/${ext_skill_name}"
                    mkdir -p "${target}"
                    cp -r "${ext_skill}"* "${target}/"
                done
            fi
            # Extension agents
            if [ -d "${ext_dir}agents" ]; then
                cp -r "${ext_dir}agents/"*.md "${AGENT_DIR}/" 2>/dev/null || true
            fi
            # Extension references
            if [ -d "${ext_dir}references" ]; then
                mkdir -p "${SKILL_DIR}/extensions/${ext_name}/references"
                cp -r "${ext_dir}references/"* "${SKILL_DIR}/extensions/${ext_name}/references/"
            fi
            # Extension scripts
            if [ -d "${ext_dir}scripts" ]; then
                mkdir -p "${SKILL_DIR}/extensions/${ext_name}/scripts"
                cp -r "${ext_dir}scripts/"* "${SKILL_DIR}/extensions/${ext_name}/scripts/"
            fi
        done
    fi

    # Copy requirements.txt to skill dir so users can retry later
    cp "${TEMP_DIR}/agent-seo/requirements.txt" "${SKILL_DIR}/requirements.txt" 2>/dev/null || true
    cp "${TEMP_DIR}/agent-seo/agent-seo.json" "${SKILL_DIR}/runtime-manifest.json" 2>/dev/null || true

    # Instructions name the canonical install root $HOME/.agents/skills/. File
    # reads do not expand variables, and the install may live elsewhere, so
    # rewrite the token to the absolute skills root in exactly the Markdown
    # files copied by this install. A second pass matches nothing.
    skills_root_esc=$(printf '%s' "${SKILLS_ROOT}/" | sed 's/[#&\\]/\\&/g')
    rewrite_doc() {
        local doc="$1" temp_doc
        temp_doc="${doc}.agent-seo-tmp"
        sed -e "s#\$HOME/.agents/skills/#${skills_root_esc}#g" "${doc}" > "${temp_doc}"
        mv "${temp_doc}" "${doc}"
    }
    if [ -f "${SKILL_DIR}/hooks/hooks.json" ]; then
        rewrite_doc "${SKILL_DIR}/hooks/hooks.json"
    fi
    for source_root in "${TEMP_DIR}/agent-seo/skills"/*; do
        [ -d "${source_root}" ] || continue
        skill_name=$(basename "${source_root}")
        while IFS= read -r -d '' source_doc; do
            relative_doc=${source_doc#"${source_root}/"}
            doc="${SKILLS_ROOT}/${skill_name}/${relative_doc}"
            [ -f "${doc}" ] && rewrite_doc "${doc}"
        done < <(find "${source_root}" -type f -name '*.md' -print0)
    done
    for source_root in "${TEMP_DIR}/agent-seo/extensions"/*/skills/*; do
        [ -d "${source_root}" ] || continue
        skill_name=$(basename "${source_root}")
        while IFS= read -r -d '' source_doc; do
            relative_doc=${source_doc#"${source_root}/"}
            doc="${SKILLS_ROOT}/${skill_name}/${relative_doc}"
            [ -f "${doc}" ] && rewrite_doc "${doc}"
        done < <(find "${source_root}" -type f -name '*.md' -print0)
    done
    for source_root in "${TEMP_DIR}/agent-seo/extensions"/*/references; do
        [ -d "${source_root}" ] || continue
        ext_name=$(basename "$(dirname "${source_root}")")
        while IFS= read -r -d '' source_doc; do
            relative_doc=${source_doc#"${source_root}/"}
            doc="${SKILL_DIR}/extensions/${ext_name}/references/${relative_doc}"
            [ -f "${doc}" ] && rewrite_doc "${doc}"
        done < <(find "${source_root}" -type f -name '*.md' -print0)
    done
    for source_doc in "${TEMP_DIR}/agent-seo/agents"/*.md "${TEMP_DIR}/agent-seo/extensions"/*/agents/*.md; do
        [ -f "${source_doc}" ] || continue
        doc="${AGENT_DIR}/$(basename "${source_doc}")"
        [ -f "${doc}" ] && rewrite_doc "${doc}"
    done
    [ -f "${SKILL_DIR}/hooks/hooks.json" ] && rewrite_doc "${SKILL_DIR}/hooks/hooks.json"

    # Expose the same installed skills to every other requested harness.
    link_into() {
        local src="$1" dest="$2"
        if [ -L "${dest}" ] || [ ! -e "${dest}" ]; then
            ln -sfn "${src}" "${dest}" 2>/dev/null || cp -r "${src}" "${dest}"
        else
            echo "  Skipped ${dest}: exists and is not a link"
        fi
    }
    for root in "${LINK_ROOTS[@]+"${LINK_ROOTS[@]}"}"; do
        mkdir -p "${root}"
        echo "→ Linking skills into ${root}..."
        for installed in "${SKILLS_ROOT}"/seo "${SKILLS_ROOT}"/seo-*; do
            [ -d "${installed}" ] || continue
            link_into "${installed}" "${root}/$(basename "${installed}")"
        done
    done
    if [ "${CLAUDE_AGENTS}" -eq 1 ]; then
        mkdir -p "${HOME}/.claude/agents"
        echo "→ Linking specialist agents into ${HOME}/.claude/agents..."
        for agent in "${AGENT_DIR}"/seo-*.md; do
            [ -f "${agent}" ] || continue
            link_into "${agent}" "${HOME}/.claude/agents/$(basename "${agent}")"
        done
    fi

    echo "→ Creating isolated Python runtime..."
    set +e
    "${SKILL_DIR}/scripts/agent-seo" setup
    runtime_status=$?
    set -e
    if [ "${runtime_status}" -ne 0 ] && [ "${runtime_status}" -ne 10 ]; then
        echo "✗ Core Python runtime setup failed. Installation is incomplete." >&2
        exit 1
    elif [ "${runtime_status}" -eq 10 ]; then
        echo "⚠ Core runtime installed, but Chromium setup is incomplete." >&2
    fi

    echo ""
    echo "✓ Agent SEO installed into ${SKILLS_ROOT}"
    echo ""
    echo "Usage: open your agent (Codex, Devin, Claude Code, Cursor, Gemini CLI, ...)"
    echo "and ask for the skill, e.g. \"seo audit https://example.com\""
    echo "(slash-command harnesses: /seo audit https://example.com)."
    echo ""
    echo "Python deps location: ${SKILL_DIR}/requirements.txt"
    echo "To uninstall: bash uninstall.sh --dir ${SKILLS_ROOT}"
}

main "$@"
