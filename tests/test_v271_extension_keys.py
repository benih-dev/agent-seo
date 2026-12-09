"""v2.7.1: the Profound and SE Ranking keys must be usable, not just stored.

v2.7.1 moved both keys out of ~/.claude/settings.json into
~/.config/agent-seo/<vendor>.json, but nothing read them back. These tests
cover the request helpers (the key reaches the documented auth header of the
official host and nowhere else) and the installer follow-ups (legacy
settings.json entry removed, skill pointed at an install that has a runtime).
"""

from __future__ import annotations

import importlib.util
import json
import os
import shutil
import stat
import subprocess
import sys
from contextlib import contextmanager
from pathlib import Path

import pytest

pytest.importorskip("requests")

ROOT = Path(__file__).resolve().parents[1]
SECRET = "CFG-SECRET-KEY-0123456789"

# ext, env var, config file, official host, auth header, header value prefix,
# a valid GET path, a valid POST path
VENDORS = [
    ("profound", "PROFOUND_API_KEY", "profound.json", "api.tryprofound.com", "X-API-Key", "",
     "/v1/org/categories", "/v2/reports/citations"),
    ("seranking", "SERANKING_API_KEY", "seranking.json", "api.seranking.com", "Authorization", "Token ",
     "/v1/domain/competitors", "/v1/backlinks/summary"),
]
VENDOR_IDS = [v[0] for v in VENDORS]


def _load(ext: str):
    path = ROOT / "extensions" / ext / "scripts" / f"{ext}_api.py"
    spec = importlib.util.spec_from_file_location(f"v271_{ext}_api", path)
    assert spec and spec.loader
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class _FakeResponse:
    def __init__(self, status=200, body=b'{"ok": true}', headers=None):
        self.status_code = status
        self._body = body
        self.headers = headers or {"Content-Type": "application/json"}
        self.closed = False

    def iter_content(self, chunk_size=65536):
        for start in range(0, len(self._body), chunk_size):
            yield self._body[start:start + chunk_size]

    def close(self):
        self.closed = True


class _FakeNetwork:
    """Stands in for url_safety.safe_requests_session; records what is sent."""

    def __init__(self, response=None):
        self.response = response or _FakeResponse()
        self.session_urls: list[tuple[str, dict]] = []
        self.calls: list[tuple[str, str, dict]] = []

    @contextmanager
    def session(self, url, **options):
        self.session_urls.append((url, options))
        yield self

    def request(self, method, url, **kwargs):
        self.calls.append((method, url, kwargs))
        return self.response


def _configure(monkeypatch, tmp_path, env_var, cfg_file, key=SECRET):
    monkeypatch.setenv("AGENT_SEO_PROFILE_DIR", str(tmp_path))
    monkeypatch.delenv(env_var, raising=False)
    if key is not None:
        (tmp_path / cfg_file).write_text(json.dumps({env_var: key}), encoding="utf-8")


@pytest.mark.parametrize("ext,env_var,cfg_file,host,header,prefix,get_path,post_path", VENDORS, ids=VENDOR_IDS)
def test_helper_sends_config_file_key_to_official_host(
    tmp_path, monkeypatch, capsys, ext, env_var, cfg_file, host, header, prefix, get_path, post_path
):
    mod = _load(ext)
    _configure(monkeypatch, tmp_path, env_var, cfg_file)
    net = _FakeNetwork(_FakeResponse(body=b'{"data": [1, 2]}'))
    monkeypatch.setattr(mod, "safe_requests_session", net.session)

    assert mod.main(["GET", get_path, "--param", "source=us", "--param", "domain=example.com"]) == 0
    captured = capsys.readouterr()
    assert json.loads(captured.out) == {"data": [1, 2]}

    (method, url, kwargs), = net.calls
    assert method == "GET"
    assert url == f"https://{host}{get_path}?source=us&domain=example.com"
    assert net.session_urls == [(url, {"public_only": True})]
    assert kwargs["headers"][header] == prefix + SECRET
    assert kwargs["allow_redirects"] is False
    assert kwargs["stream"] is True
    assert kwargs["timeout"] == mod.TIMEOUT_SECONDS
    assert "json" not in kwargs
    # The key travels in the header only: not in the URL, not in any output.
    assert SECRET not in url
    assert SECRET not in captured.out + captured.err
    assert net.response.closed


@pytest.mark.parametrize("ext,env_var,cfg_file,host,header,prefix,get_path,post_path", VENDORS, ids=VENDOR_IDS)
def test_helper_posts_json_body_and_env_var_overrides_config(
    tmp_path, monkeypatch, capsys, ext, env_var, cfg_file, host, header, prefix, get_path, post_path
):
    mod = _load(ext)
    _configure(monkeypatch, tmp_path, env_var, cfg_file)
    monkeypatch.setenv(env_var, "ENV-SECRET-KEY-987")
    net = _FakeNetwork()
    monkeypatch.setattr(mod, "safe_requests_session", net.session)

    assert mod.main(["post", post_path, "--data", '{"target": "example.com"}']) == 0
    out = capsys.readouterr()
    (method, url, kwargs), = net.calls
    assert (method, url) == ("POST", f"https://{host}{post_path}")
    assert kwargs["json"] == {"target": "example.com"}
    assert kwargs["headers"][header] == prefix + "ENV-SECRET-KEY-987"
    assert "ENV-SECRET-KEY-987" not in out.out + out.err
    assert SECRET not in out.out + out.err


@pytest.mark.parametrize("ext,env_var,cfg_file,host,header,prefix,get_path,post_path", VENDORS, ids=VENDOR_IDS)
def test_helper_exits_nonzero_with_clear_message_when_no_key(
    tmp_path, monkeypatch, capsys, ext, env_var, cfg_file, host, header, prefix, get_path, post_path
):
    mod = _load(ext)
    _configure(monkeypatch, tmp_path, env_var, cfg_file, key=None)
    net = _FakeNetwork()
    monkeypatch.setattr(mod, "safe_requests_session", net.session)

    assert mod.main(["GET", get_path]) == 2
    captured = capsys.readouterr()
    assert captured.out == ""
    assert "API key is configured" in captured.err
    assert f"extensions/{ext}/install.sh" in captured.err
    assert env_var in captured.err
    assert net.calls == []


@pytest.mark.parametrize("ext,env_var,cfg_file,host,header,prefix,get_path,post_path", VENDORS, ids=VENDOR_IDS)
@pytest.mark.parametrize(
    "method,path,params",
    [
        ("GET", "https://evil.example/v1/x", []),
        ("GET", "//evil.example/v1/x", []),
        ("GET", "/v1/x@evil.example/y", []),
        ("GET", "/v1/../admin", []),
        ("GET", "/v1/x?apikey=1", []),
        ("GET", "/v1/x#frag", []),
        ("GET", "/v1/x y", []),
        ("GET", "/v1/x\r\nHost: evil.example", []),
        ("GET", "/v9/x", []),
        ("DELETE", "/v1/x", []),
        ("PATCH", "/v1/x", []),
        ("POST", "/v1/org/categories/abc/prompts", []),
        ("POST", "/v1/se-visible/projects", []),
        ("GET", "/v1/x", [("apikey", "abc")]),
        ("GET", "/v1/x", [("token", "abc")]),
        ("GET", "/v1/x", [("bad key", "abc")]),
    ],
)
def test_helper_refuses_other_hosts_methods_and_secret_params(
    tmp_path, monkeypatch, capsys, ext, env_var, cfg_file, host, header, prefix, get_path, post_path,
    method, path, params,
):
    mod = _load(ext)
    with pytest.raises(mod.RequestRefused):
        mod.build_url(method, path, params)

    # Through the CLI nothing is sent and the key is never loaded into output.
    _configure(monkeypatch, tmp_path, env_var, cfg_file)
    net = _FakeNetwork()
    monkeypatch.setattr(mod, "safe_requests_session", net.session)
    argv = [method, path] + [arg for key, value in params for arg in ("--param", f"{key}={value}")]
    try:
        code = mod.main(argv)
    except SystemExit as exc:  # argparse rejects methods outside GET/POST
        code = exc.code
    assert code == 2
    assert net.calls == []
    captured = capsys.readouterr()
    assert SECRET not in captured.out + captured.err


@pytest.mark.parametrize("ext,env_var,cfg_file,host,header,prefix,get_path,post_path", VENDORS, ids=VENDOR_IDS)
def test_helper_allowlist_is_one_https_host(ext, env_var, cfg_file, host, header, prefix, get_path, post_path):
    mod = _load(ext)
    assert mod.API_HOST == host
    mod.assert_allowed_url(f"https://{host}/v1/x")
    for url in (
        f"http://{host}/v1/x",
        f"https://{host}.evil.example/v1/x",
        f"https://evil.example/{host}/v1/x",
        f"https://user:pw@{host}/v1/x",
        f"https://{host}:8443/v1/x",
        f"https://{host}@evil.example/v1/x",
        "https://169.254.169.254/v1/x",
    ):
        with pytest.raises(mod.RequestRefused):
            mod.assert_allowed_url(url)


@pytest.mark.parametrize("ext,env_var,cfg_file,host,header,prefix,get_path,post_path", VENDORS, ids=VENDOR_IDS)
@pytest.mark.parametrize("status", [301, 302, 307, 308])
def test_helper_refuses_redirects(
    tmp_path, monkeypatch, capsys, ext, env_var, cfg_file, host, header, prefix, get_path, post_path, status
):
    mod = _load(ext)
    _configure(monkeypatch, tmp_path, env_var, cfg_file)
    net = _FakeNetwork(_FakeResponse(status=status, body=b"", headers={"Location": "https://evil.example/steal"}))
    monkeypatch.setattr(mod, "safe_requests_session", net.session)

    assert mod.main(["GET", get_path]) == 1
    captured = capsys.readouterr()
    assert captured.out == ""
    assert "redirect" in captured.err
    assert len(net.calls) == 1  # the redirect target is never requested
    assert net.calls[0][2]["allow_redirects"] is False
    assert SECRET not in captured.err


@pytest.mark.parametrize("ext,env_var,cfg_file,host,header,prefix,get_path,post_path", VENDORS, ids=VENDOR_IDS)
def test_helper_never_prints_key_from_error_bodies_or_exceptions(
    tmp_path, monkeypatch, capsys, ext, env_var, cfg_file, host, header, prefix, get_path, post_path
):
    mod = _load(ext)
    _configure(monkeypatch, tmp_path, env_var, cfg_file)

    # An upstream error body that echoes the key back.
    net = _FakeNetwork(_FakeResponse(status=401, body=f'{{"message": "bad key {SECRET}"}}'.encode()))
    monkeypatch.setattr(mod, "safe_requests_session", net.session)
    assert mod.main(["GET", get_path]) == 1
    captured = capsys.readouterr()
    assert "HTTP 401" in captured.err
    assert SECRET not in captured.out + captured.err

    # A transport exception whose text contains the key.
    class _Boom(_FakeNetwork):
        def request(self, method, url, **kwargs):
            raise RuntimeError(f"connection failed with header {kwargs['headers']}")

    boom = _Boom()
    monkeypatch.setattr(mod, "safe_requests_session", boom.session)
    assert mod.main(["GET", get_path]) == 1
    captured = capsys.readouterr()
    assert "request failed" in captured.err
    assert SECRET not in captured.out + captured.err

    # A success body that echoes the key back.
    echo = _FakeNetwork(_FakeResponse(body=json.dumps({"your_key": SECRET}).encode()))
    monkeypatch.setattr(mod, "safe_requests_session", echo.session)
    assert mod.main(["GET", get_path]) == 0
    captured = capsys.readouterr()
    assert SECRET not in captured.out + captured.err


@pytest.mark.parametrize("ext,env_var,cfg_file,host,header,prefix,get_path,post_path", VENDORS, ids=VENDOR_IDS)
def test_helper_bounds_response_size_and_rejects_non_json(
    tmp_path, monkeypatch, capsys, ext, env_var, cfg_file, host, header, prefix, get_path, post_path
):
    mod = _load(ext)
    _configure(monkeypatch, tmp_path, env_var, cfg_file)
    monkeypatch.setattr(mod, "MAX_RESPONSE_BYTES", 1024)
    big = _FakeNetwork(_FakeResponse(body=b'"' + b"a" * 4096 + b'"'))
    monkeypatch.setattr(mod, "safe_requests_session", big.session)
    assert mod.main(["GET", get_path]) == 1
    assert "exceeded 1024 bytes" in capsys.readouterr().err

    html = _FakeNetwork(_FakeResponse(body=b"<html>login</html>", headers={"Content-Type": "text/html"}))
    monkeypatch.setattr(mod, "safe_requests_session", html.session)
    assert mod.main(["GET", get_path]) == 1
    captured = capsys.readouterr()
    assert captured.out == ""
    assert "non-JSON" in captured.err


@pytest.mark.parametrize("ext,env_var,cfg_file,host,header,prefix,get_path,post_path", VENDORS, ids=VENDOR_IDS)
def test_helper_has_no_key_argument_and_is_reachable_through_the_launcher(
    tmp_path, ext, env_var, cfg_file, host, header, prefix, get_path, post_path
):
    source = (ROOT / "extensions" / ext / "scripts" / f"{ext}_api.py").read_text(encoding="utf-8")
    for flag in ("--api-key", "--key", "--token"):
        assert f'"{flag}"' not in source
    assert "load_api_key" in source

    spec = importlib.util.spec_from_file_location("v271_runtime", ROOT / "scripts" / "runtime.py")
    assert spec and spec.loader
    runtime = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(runtime)
    script = f"{ext}_api.py"
    # Plugin layout, and the manual layout the installer creates.
    assert runtime._resolve_script(ROOT, script, ext) == (ROOT / "extensions" / ext / "scripts" / script).resolve()
    manual_root = tmp_path / "skills" / "seo"
    manual_scripts = manual_root / "extensions" / ext / "scripts"
    manual_scripts.mkdir(parents=True)
    (manual_scripts / script).write_text("print('ok')\n", encoding="utf-8")
    assert runtime._resolve_script(manual_root, script, ext) == (manual_scripts / script).resolve()

    # Both SKILL.md files route every command through the helper via the launcher.
    skill = (ROOT / "extensions" / ext / "skills" / f"seo-{ext}" / "SKILL.md").read_text(encoding="utf-8")
    assert f'"$HOME/.agents/skills/seo/scripts/agent-seo" run --extension {ext} {script}' in skill
    assert f"`~/.config/agent-seo/{cfg_file}` directly into context" in skill
    assert "## Security" in skill
    assert len(skill.splitlines()) < 500


@pytest.mark.parametrize("ext,env_var,cfg_file,host,header,prefix,get_path,post_path", VENDORS, ids=VENDOR_IDS)
@pytest.mark.skipif(os.name != "posix", reason="runs the helper as a child process from a POSIX layout")
def test_helper_runs_as_a_script_from_the_manual_layouts(
    tmp_path, ext, env_var, cfg_file, host, header, prefix, get_path, post_path
):
    """The copied helper finds url_safety.py next to a manual install and
    fails with the no-key message (exit 2) before any network use."""
    skills = tmp_path / "home" / ".agents" / "skills"
    core = skills / "seo" / "scripts"
    core.mkdir(parents=True)
    shutil.copy(ROOT / "scripts" / "url_safety.py", core / "url_safety.py")
    env = {k: v for k, v in os.environ.items() if k not in (env_var, "AGENT_SEO_PROFILE_DIR", "PYTHONPATH")}
    env["HOME"] = str(tmp_path / "home")
    for scripts_dir in (skills / "seo" / "extensions" / ext / "scripts", skills / f"seo-{ext}" / "scripts"):
        scripts_dir.mkdir(parents=True)
        for name in (f"{ext}_auth.py", f"{ext}_api.py"):
            shutil.copy(ROOT / "extensions" / ext / "scripts" / name, scripts_dir / name)
        res = subprocess.run(
            [sys.executable, str(scripts_dir / f"{ext}_api.py"), "GET", get_path],
            capture_output=True, text=True, env=env, cwd=str(tmp_path), timeout=60,
        )
        assert res.returncode == 2, res.stdout + res.stderr
        assert "API key is configured" in res.stderr


# ---------------------------------------------------------------------------
# Installers
# ---------------------------------------------------------------------------


def _run_installer(installer: Path, home: Path, key: str = "new-key-123", *args: str) -> subprocess.CompletedProcess:
    env = os.environ.copy()
    env["HOME"] = str(home)
    for name in ("AGENT_SEO_PROFILE_DIR", "AGENT_SEO_SKILLS_DIR", "AGENT_SEO_HARNESS"):
        env.pop(name, None)
    return subprocess.run(
        ["bash", str(installer), *args], input=f"{key}\n", text=True, capture_output=True, env=env, timeout=60
    )


@pytest.mark.parametrize("ext,env_var,cfg_file,host,header,prefix,get_path,post_path", VENDORS, ids=VENDOR_IDS)
@pytest.mark.parametrize("harness,root", [(None, ".agents/skills"), ("codex", ".agents/skills"), ("claude", ".claude/skills")])
@pytest.mark.skipif(os.name != "posix", reason="bash installer execution test requires POSIX")
def test_install_sh_stores_the_key_and_points_the_skill_at_the_harness_root(
    tmp_path, harness, root, ext, env_var, cfg_file, host, header, prefix, get_path, post_path
):
    home = tmp_path / "home"
    skills = home / root
    (skills / "seo").mkdir(parents=True)
    args = ("--harness", harness) if harness else ()
    res = _run_installer(ROOT / "extensions" / ext / "install.sh", home, "new-key-123", *args)
    assert res.returncode == 0, res.stdout + res.stderr

    cfg = home / ".config" / "agent-seo" / cfg_file
    assert json.loads(cfg.read_text(encoding="utf-8"))[env_var] == "new-key-123"
    assert stat.S_IMODE(cfg.stat().st_mode) == 0o600
    assert "new-key-123" not in res.stdout + res.stderr
    text = (skills / f"seo-{ext}" / "SKILL.md").read_text(encoding="utf-8")
    assert f'"{skills}/seo/scripts/agent-seo" run --extension {ext}' in text
    assert "$HOME/.agents/skills/" not in text
    for copy in (skills / f"seo-{ext}" / "scripts", skills / "seo" / "extensions" / ext / "scripts"):
        assert (copy / f"{ext}_api.py").is_file()
    # Credentials never go into a harness settings file.
    assert not (home / ".claude" / "settings.json").exists()


@pytest.mark.parametrize("ext,env_var,cfg_file,host,header,prefix,get_path,post_path", VENDORS, ids=VENDOR_IDS)
@pytest.mark.skipif(os.name != "posix", reason="bash installer execution test requires POSIX")
def test_install_sh_refuses_without_a_base_install(
    tmp_path, ext, env_var, cfg_file, host, header, prefix, get_path, post_path
):
    bare = tmp_path / "bare_home"
    bare.mkdir()
    res = _run_installer(ROOT / "extensions" / ext / "install.sh", bare)
    assert res.returncode == 1, res.stdout + res.stderr
    assert "not installed" in res.stdout
    assert not (bare / ".config").exists()
    assert not (bare / ".agents" / "skills" / f"seo-{ext}").exists()


@pytest.mark.parametrize("ext,env_var,cfg_file,host,header,prefix,get_path,post_path", VENDORS, ids=VENDOR_IDS)
def test_install_ps1_mirrors_the_sh_changes(ext, env_var, cfg_file, host, header, prefix, get_path, post_path):
    """PowerShell cannot run here; pin the equivalent logic by its text."""
    text = (ROOT / "extensions" / ext / "install.ps1").read_text(encoding="utf-8")
    assert "$SkillsRoot = " in text
    assert "$Doc.Replace('$HOME/.agents/skills/', $SkillsRootFwd)" in text
    # helper copied wherever the auth script is copied
    assert text.count(f"{ext}_api.py") >= 3
    assert "Nothing was saved" in text
    for gone in ("plugins/cache", "CLAUDE_PLUGIN_ROOT", ".claude/settings.json", ".claude\\settings.json"):
        assert gone not in text
