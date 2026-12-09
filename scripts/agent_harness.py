#!/usr/bin/env python3
"""Harness locations for Agent SEO installers: skills roots and MCP configs.

Agent SEO is a plain Agent Skills tree, so the only per-harness differences
are where skills are discovered and where MCP servers are registered. The
shell and PowerShell installers call this module so the mapping lives in one
place. Standard library only; every config write is atomic and owner-only.

Harnesses:
    agents (default), devin, generic, opencode
                   skills ~/.agents/skills, MCP ~/.config/agent-seo/mcp.json
    codex          skills ~/.agents/skills, MCP $CODEX_HOME/config.toml
                   (mirrored from ~/.config/agent-seo/mcp.json)
    gemini         skills ~/.agents/skills, MCP ~/.gemini/settings.json
    claude         skills ~/.claude/skills, MCP ~/.claude.json
    cursor         skills ~/.cursor/skills, MCP ~/.cursor/mcp.json

Usage:
    python agent_harness.py skills-root --harness codex
    python agent_harness.py mcp-path --harness cursor
    python agent_harness.py mcp-add-http --harness gemini --name posthog --url https://mcp.posthog.com/mcp
    python agent_harness.py codex-sync --name firecrawl-mcp
    python agent_harness.py mcp-remove --harness claude --name firecrawl-mcp

Each command prints one JSON object on stdout and exits non-zero on error.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import tempfile
from pathlib import Path

HARNESSES = ("agents", "devin", "generic", "opencode", "codex", "gemini", "claude", "cursor")
ALIASES = {"claude-code": "claude", "gemini-cli": "gemini", "codex-cli": "codex"}
_TOML_HEADER = re.compile(r"^\s*\[\[?\s*([^\]]+?)\s*\]\]?\s*(?:#.*)?$")


def normalize(harness: str | None) -> str:
    name = (harness or os.environ.get("AGENT_SEO_HARNESS") or "agents").strip().lower()
    name = ALIASES.get(name, name)
    if name not in HARNESSES:
        raise ValueError(f"unknown harness {name!r}; use one of: {', '.join(HARNESSES)}")
    return name


def _home() -> Path:
    return Path(os.path.expanduser("~"))


def profile_dir() -> Path:
    raw = os.environ.get("AGENT_SEO_PROFILE_DIR", "")
    if raw:
        candidate = Path(raw).expanduser()
        if not candidate.is_absolute():
            raise ValueError("AGENT_SEO_PROFILE_DIR must be an absolute path or start with ~/")
        return candidate
    return _home() / ".config" / "agent-seo"


def skills_root(harness: str) -> Path:
    override = os.environ.get("AGENT_SEO_SKILLS_DIR")
    if override:
        return Path(override).expanduser()
    if harness == "claude":
        return _home() / ".claude" / "skills"
    if harness == "cursor":
        return _home() / ".cursor" / "skills"
    return _home() / ".agents" / "skills"


def codex_config() -> Path:
    base = os.environ.get("CODEX_HOME")
    return (Path(base).expanduser() if base else _home() / ".codex") / "config.toml"


def mcp_path(harness: str) -> Path:
    """JSON file holding an ``mcpServers`` object for this harness."""
    if harness == "claude":
        # ~/.claude.json is the file `claude mcp add` writes; settings.json is not read for MCP.
        return _home() / ".claude.json"
    if harness == "cursor":
        return _home() / ".cursor" / "mcp.json"
    if harness == "gemini":
        return _home() / ".gemini" / "settings.json"
    return profile_dir() / "mcp.json"


def _atomic_write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=str(path.parent), prefix=".agent-seo.", suffix=path.suffix)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(text)
        os.chmod(tmp, 0o600)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def _load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8") or "{}")
    except json.JSONDecodeError as exc:
        raise ValueError(f"{path} is not valid JSON. Nothing was changed; fix it and rerun.") from exc
    if not isinstance(data, dict):
        raise ValueError(f"{path} does not hold a JSON object. Nothing was changed.")
    return data


def _toml_str(value: object) -> str:
    # A JSON string literal is a valid TOML basic string.
    return json.dumps(str(value), ensure_ascii=False)


def _toml_section(name: str, entry: dict) -> str:
    lines = [f"[mcp_servers.{_toml_str(name)}]"]
    if entry.get("url") or entry.get("httpUrl"):
        lines.append(f"url = {_toml_str(entry.get('url') or entry.get('httpUrl'))}")
    else:
        lines.append(f"command = {_toml_str(entry['command'])}")
        args = ", ".join(_toml_str(a) for a in entry.get("args", []))
        lines.append(f"args = [{args}]")
    env = entry.get("env") or {}
    if env:
        lines.append("")
        lines.append(f"[mcp_servers.{_toml_str(name)}.env]")
        lines.extend(f"{_toml_str(k)} = {_toml_str(v)}" for k, v in env.items())
    return "\n".join(lines) + "\n"


def _strip_toml_server(text: str, name: str) -> str:
    keys = {f"mcp_servers.{name}", f'mcp_servers."{name}"', f"mcp_servers.'{name}'"}
    out, skipping = [], False
    for line in text.splitlines(keepends=True):
        match = _TOML_HEADER.match(line)
        if match:
            header = re.sub(r"\s*\.\s*", ".", match.group(1))
            skipping = any(header == k or header.startswith(k + ".") for k in keys)
        if not skipping:
            out.append(line)
    return "".join(out).rstrip("\n") + ("\n" if out else "")


def _write_codex(name: str, entry: dict | None) -> Path:
    path = codex_config()
    text = path.read_text(encoding="utf-8") if path.exists() else ""
    text = _strip_toml_server(text, name)
    if entry is not None:
        text = (text + "\n" if text.strip() else "") + _toml_section(name, entry)
    _atomic_write(path, text)
    return path


def _http_entry(harness: str, url: str) -> dict:
    if harness == "gemini":
        return {"httpUrl": url}
    if harness == "claude":
        return {"type": "http", "url": url}
    return {"url": url}


def cmd_mcp_add_http(harness: str, name: str, url: str) -> dict:
    path = mcp_path(harness)
    data = _load_json(path)
    data.setdefault("mcpServers", {})[name] = _http_entry(harness, url)
    _atomic_write(path, json.dumps(data, indent=2) + "\n")
    result = {"status": "ok", "harness": harness, "path": str(path)}
    if harness == "codex":
        result["codex_config"] = str(_write_codex(name, {"url": url}))
    return result


def cmd_codex_sync(name: str, source: Path | None) -> dict:
    source = source or mcp_path("codex")
    entry = _load_json(source).get("mcpServers", {}).get(name)
    if not isinstance(entry, dict):
        raise ValueError(f"no mcpServers.{name} in {source}")
    return {"status": "ok", "harness": "codex", "path": str(_write_codex(name, entry))}


def cmd_mcp_remove(harness: str, name: str) -> dict:
    path = mcp_path(harness)
    removed = False
    if path.exists():
        data = _load_json(path)
        servers = data.get("mcpServers")
        if isinstance(servers, dict) and name in servers:
            del servers[name]
            _atomic_write(path, json.dumps(data, indent=2) + "\n")
            removed = True
    result = {"status": "ok", "harness": harness, "path": str(path), "removed": removed}
    if harness == "codex" and codex_config().exists():
        result["codex_config"] = str(_write_codex(name, None))
    return result


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = parser.add_subparsers(dest="command", required=True)
    for cmd in ("skills-root", "mcp-path", "mcp-add-http", "mcp-remove"):
        p = sub.add_parser(cmd)
        p.add_argument("--harness", default=None)
        if cmd in ("mcp-add-http", "mcp-remove"):
            p.add_argument("--name", required=True)
        if cmd == "mcp-add-http":
            p.add_argument("--url", required=True)
    p = sub.add_parser("codex-sync")
    p.add_argument("--name", required=True)
    p.add_argument("--source", type=Path, default=None)
    parser.add_argument("--plain", action="store_true", help="print only the path (skills-root, mcp-path)")
    args = parser.parse_args(argv)

    try:
        if args.command == "codex-sync":
            result = cmd_codex_sync(args.name, args.source)
        else:
            harness = normalize(args.harness)
            if args.command == "skills-root":
                result = {"harness": harness, "path": str(skills_root(harness))}
            elif args.command == "mcp-path":
                result = {"harness": harness, "path": str(mcp_path(harness))}
            elif args.command == "mcp-add-http":
                result = cmd_mcp_add_http(harness, args.name, args.url)
            else:
                result = cmd_mcp_remove(harness, args.name)
    except (ValueError, OSError) as exc:
        print(json.dumps({"status": "error", "error": str(exc)}))
        return 1
    print(result["path"] if args.plain else json.dumps(result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
