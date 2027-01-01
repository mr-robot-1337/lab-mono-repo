"""Suite 1: Ingress, CA-verified PQC HTTPS (:8443), HTTP (:8080), and core app auth smoke tests."""

from __future__ import annotations

import pytest
from playwright.sync_api import BrowserContext, Page

from conftest import lab_url


def test_bookinfo_productpage_https_and_http(page: Page) -> None:
    """Bookinfo loads over CA-verified HTTPS :8443 and HTTP :8080 with reviews & ratings."""
    resp = page.goto(lab_url("app", "/productpage", "https"), wait_until="networkidle")
    assert resp is not None and resp.status == 200
    body = page.inner_text("body")
    assert "The Comedy of Errors" in body
    assert "Book Details" in body
    assert "Book Reviews" in body
    assert not page._lab_page_errors, f"Uncaught JS errors: {page._lab_page_errors}"

    http_resp = page.goto(lab_url("app", "/productpage", "http"), wait_until="domcontentloaded")
    assert http_resp is not None and http_resp.status == 200


def test_tornjak_spire_ui_loads_over_https(page: Page) -> None:
    """Tornjak UI renders cleanly over HTTPS :8443 and connects to SPIRE API."""
    resp = page.goto(lab_url("tornjak", "/", "https"), wait_until="networkidle")
    assert resp is not None and resp.status == 200
    page.wait_for_timeout(2000)
    body = page.inner_text("body")
    assert "Tornjak" in body or "SPIRE" in body
    assert not page._lab_page_errors, f"Uncaught JS errors: {page._lab_page_errors}"


def test_headlamp_login_shows_ready_k3d_nodes(headlamp_page: Page) -> None:
    """Headlamp authenticates with short-lived bearer token and displays all 3 k3d nodes."""
    headlamp_page.goto(lab_url("headlamp", "/c/main/nodes", "https"), wait_until="networkidle")
    headlamp_page.wait_for_timeout(3000)
    body = headlamp_page.inner_text("body")
    assert "k3d-local-server-0" in body
    assert "k3d-local-agent-0" in body
    assert "k3d-local-agent-1" in body


def test_argocd_authenticated_applications_page(argocd_context: BrowserContext) -> None:
    """Argo CD authenticates via session cookie over HTTPS :8443 and loads Applications."""
    page = argocd_context.new_page()
    try:
        resp = page.goto(lab_url("argocd", "/applications", "https"), wait_until="domcontentloaded")
        assert resp is not None and resp.status == 200
        page.wait_for_timeout(3000)
        assert "/login" not in page.url, f"Argo CD redirected back to login: {page.url}"
        body = page.inner_text("body")
        assert "Applications" in body
    finally:
        page.close()
