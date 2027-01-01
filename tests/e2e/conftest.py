"""Shared Playwright fixtures, dual-port TCP proxy, and lab auth helpers."""

from __future__ import annotations

import asyncio
import base64
import json
import os
import ssl
import threading
import urllib.parse
import urllib.request
from pathlib import Path

import pytest
from playwright.sync_api import Browser, BrowserContext, Page, sync_playwright

TARGET_HOST = os.environ.get("TARGET_HOST", "172.18.0.5")
TARGET_HTTP_PORT = int(os.environ.get("TARGET_HTTP_PORT", "80"))
TARGET_HTTPS_PORT = int(os.environ.get("TARGET_HTTPS_PORT", "443"))
LOCAL_HTTP_PORT = int(os.environ.get("LOCAL_HTTP_PORT", "8080"))
LOCAL_HTTPS_PORT = int(os.environ.get("LOCAL_HTTPS_PORT", "8443"))
DOMAIN = os.environ.get("LAB_DOMAIN", "lab.localhost")

GRAFANA_ADMIN_SECRET = os.environ.get("GRAFANA_ADMIN_SECRET", "").strip()
ARGOCD_ADMIN_SECRET = os.environ.get("ARGOCD_ADMIN_SECRET", "").strip()
HEADLAMP_TOKEN = os.environ.get("HEADLAMP_TOKEN", "").strip()
CA_CERT_PATH = Path(os.environ.get("LAB_CA_CERT", "/certs/lab-ingress-ca.crt"))
REPORT_DIR = Path(os.environ.get("REPORT_DIR", "/out/report"))
SCREENSHOTS_DIR = Path(os.environ.get("SCREENSHOTS_DIR", "/screenshots"))
KVM_ENABLED = os.environ.get("KVM_ENABLED", "0") == "1"


def lab_url(subdomain: str, path: str = "/", scheme: str = "https") -> str:
    port = LOCAL_HTTPS_PORT if scheme == "https" else LOCAL_HTTP_PORT
    if not path.startswith("/"):
        path = "/" + path
    return f"{scheme}://{subdomain}.{DOMAIN}:{port}{path}"


def _ssl_context() -> ssl.SSLContext:
    if CA_CERT_PATH.exists():
        return ssl.create_default_context(cafile=str(CA_CERT_PATH))
    return ssl.create_default_context()


def prom_query(expr: str) -> list[dict]:
    """Run an instant PromQL query through Grafana's authenticated Prometheus proxy over PQC HTTPS."""
    auth = base64.b64encode(f"admin:{GRAFANA_ADMIN_SECRET}".encode("utf-8")).decode("ascii")
    qs = urllib.parse.urlencode({"query": expr})
    ctx = _ssl_context()
    url = f"https://grafana.{DOMAIN}:{LOCAL_HTTPS_PORT}/api/datasources/proxy/uid/prometheus/api/v1/query?{qs}"
    req = urllib.request.Request(url, headers={"Authorization": f"Basic {auth}"})
    with urllib.request.urlopen(req, context=ctx, timeout=20) as resp:
        payload = json.loads(resp.read().decode("utf-8"))
    assert payload.get("status") == "success", f"PromQL query failed: {payload}"
    return payload.get("data", {}).get("result", [])


def get_argocd_session_token() -> str:
    assert ARGOCD_ADMIN_SECRET, "ARGOCD_ADMIN_SECRET env var is required"
    ctx = _ssl_context()
    req = urllib.request.Request(
        f"https://argocd.{DOMAIN}:{LOCAL_HTTPS_PORT}/api/v1/session",
        data=json.dumps({"username": "admin", "password": ARGOCD_ADMIN_SECRET}).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, context=ctx, timeout=20) as resp:
        return json.loads(resp.read().decode("utf-8"))["token"]


async def _pipe(reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
    try:
        while True:
            data = await reader.read(65536)
            if not data:
                break
            writer.write(data)
            await writer.drain()
    except Exception:
        pass
    finally:
        try:
            writer.close()
        except Exception:
            pass


def _make_handler(target_port: int):
    async def _handle(cr: asyncio.StreamReader, cw: asyncio.StreamWriter) -> None:
        try:
            rr, rw = await asyncio.open_connection(TARGET_HOST, target_port)
        except Exception:
            cw.close()
            return
        await asyncio.gather(_pipe(cr, rw), _pipe(rr, cw))

    return _handle


@pytest.fixture(scope="session", autouse=True)
def tcp_proxy():
    """Forward container loopback :8080 and :8443 to k3d-local-serverlb :80 and :443."""
    loop = asyncio.new_event_loop()
    ready = threading.Event()

    def _run() -> None:
        asyncio.set_event_loop(loop)

        async def _serve() -> None:
            http_srv = await asyncio.start_server(
                _make_handler(TARGET_HTTP_PORT), "127.0.0.1", LOCAL_HTTP_PORT
            )
            https_srv = await asyncio.start_server(
                _make_handler(TARGET_HTTPS_PORT), "127.0.0.1", LOCAL_HTTPS_PORT
            )
            ready.set()
            async with http_srv, https_srv:
                await asyncio.gather(http_srv.serve_forever(), https_srv.serve_forever())

        loop.run_until_complete(_serve())

    thread = threading.Thread(target=_run, daemon=True)
    thread.start()
    assert ready.wait(timeout=10), "Timed out starting dual-port TCP proxy"
    yield


@pytest.fixture(scope="session")
def browser() -> Browser:
    with sync_playwright() as p:
        b = p.chromium.launch(
            headless=True,
            args=["--no-sandbox", "--disable-dev-shm-usage"],
        )
        yield b
        b.close()


@pytest.fixture()
def context(browser: Browser) -> BrowserContext:
    ctx = browser.new_context(
        viewport={"width": 1440, "height": 960},
        device_scale_factor=1.5,
        ignore_https_errors=False,
    )
    ctx.set_default_timeout(30000)
    yield ctx
    ctx.close()


@pytest.fixture()
def page(context: BrowserContext, request: pytest.FixtureRequest) -> Page:
    pg = context.new_page()
    errors: list[str] = []
    pg.on("pageerror", lambda exc: errors.append(str(exc)))
    pg._lab_page_errors = errors  # type: ignore[attr-defined]
    yield pg
    # Capture screenshot on failure for easy debugging
    rep_call = getattr(request.node, "rep_call", None)
    if rep_call and rep_call.failed:
        fail_dir = REPORT_DIR / "failures"
        fail_dir.mkdir(parents=True, exist_ok=True)
        safe_name = request.node.name.replace("/", "_").replace(" ", "_")
        try:
            pg.screenshot(path=str(fail_dir / f"{safe_name}.png"), full_page=True)
        except Exception:
            pass
    pg.close()


@pytest.hookimpl(tryfirst=True, hookwrapper=True)
def pytest_runtest_makereport(item, call):
    outcome = yield
    rep = outcome.get_result()
    setattr(item, f"rep_{rep.when}", rep)


@pytest.fixture(scope="session")
def grafana_context(browser: Browser) -> BrowserContext:
    assert GRAFANA_ADMIN_SECRET, "GRAFANA_ADMIN_SECRET env var is required"
    ctx = browser.new_context(
        viewport={"width": 1440, "height": 1080},
        device_scale_factor=1.5,
        ignore_https_errors=False,
    )
    ctx.set_default_timeout(30000)
    pg = ctx.new_page()
    pg.goto(lab_url("grafana", "/login"), wait_until="networkidle")
    pg.fill('input[name="user"]', "admin")
    pg.fill('input[name="password"]', GRAFANA_ADMIN_SECRET)
    pg.click('button[type="submit"]')
    pg.wait_for_url(lambda u: "/login" not in u, timeout=20000)
    pg.close()
    yield ctx
    ctx.close()


@pytest.fixture()
def grafana_page(grafana_context: BrowserContext, request: pytest.FixtureRequest) -> Page:
    pg = grafana_context.new_page()
    errors: list[str] = []
    pg.on("pageerror", lambda exc: errors.append(str(exc)))
    pg._lab_page_errors = errors  # type: ignore[attr-defined]
    yield pg
    rep_call = getattr(request.node, "rep_call", None)
    if rep_call and rep_call.failed:
        fail_dir = REPORT_DIR / "failures"
        fail_dir.mkdir(parents=True, exist_ok=True)
        safe_name = request.node.name.replace("/", "_").replace(" ", "_")
        try:
            pg.screenshot(path=str(fail_dir / f"{safe_name}.png"), full_page=True)
        except Exception:
            pass
    pg.close()


@pytest.fixture(scope="session")
def argocd_context(browser: Browser) -> BrowserContext:
    token = get_argocd_session_token()
    ctx = browser.new_context(
        viewport={"width": 1440, "height": 900},
        device_scale_factor=1.5,
        ignore_https_errors=False,
    )
    ctx.set_default_timeout(30000)
    ctx.add_cookies(
        [
            {
                "name": "argocd.token",
                "value": token,
                "url": lab_url("argocd", "/"),
            }
        ]
    )
    yield ctx
    ctx.close()


@pytest.fixture()
def headlamp_page(context: BrowserContext, request: pytest.FixtureRequest) -> Page:
    assert HEADLAMP_TOKEN, "HEADLAMP_TOKEN env var is required"
    pg = context.new_page()
    errors: list[str] = []
    pg.on("pageerror", lambda exc: errors.append(str(exc)))
    pg._lab_page_errors = errors  # type: ignore[attr-defined]
    pg.goto(lab_url("headlamp", "/"), wait_until="networkidle")
    pg.wait_for_timeout(1500)
    token_input = pg.locator('input#token, input[type="password"], textarea').first
    if token_input.is_visible():
        token_input.fill(HEADLAMP_TOKEN)
        pg.locator('button[type="submit"], button:has-text("Authenticate")').first.click()
        pg.wait_for_timeout(3500)
    for sel in [
        'button:has-text("Open your cluster")',
        'button[aria-label="close"]',
        'button[aria-label="Close"]',
    ]:
        btn = pg.locator(sel).first
        if btn.is_visible():
            btn.click()
            pg.wait_for_timeout(1000)
            break
    yield pg
    rep_call = getattr(request.node, "rep_call", None)
    if rep_call and rep_call.failed:
        fail_dir = REPORT_DIR / "failures"
        fail_dir.mkdir(parents=True, exist_ok=True)
        safe_name = request.node.name.replace("/", "_").replace(" ", "_")
        try:
            pg.screenshot(path=str(fail_dir / f"{safe_name}.png"), full_page=True)
        except Exception:
            pass
    pg.close()
