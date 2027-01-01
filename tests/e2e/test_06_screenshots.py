"""Suite 6 (@screenshots): Repeatable README screenshot generator (invoked via 'make screenshots')."""

from __future__ import annotations

import pytest
from playwright.sync_api import BrowserContext, Page

from conftest import KVM_ENABLED, SCREENSHOTS_DIR, lab_url

pytestmark = pytest.mark.screenshots


def test_capture_grafana_dashboards(grafana_page: Page) -> None:
    """Capture fresh Grafana PQC, SPIRE, Security Posture, and (if enabled) KubeVirt dashboards."""
    SCREENSHOTS_DIR.mkdir(parents=True, exist_ok=True)
    dashboards = [
        ("spire-mtls-lab", "09-spire-mtls-dashboard.png"),
        ("pqc-tls-overview", "16-grafana-pqc-tls-dashboard.png"),
        ("security-posture-lab", "18-grafana-security-posture-dashboard.png"),
    ]
    if KVM_ENABLED:
        dashboards.append(("kubevirt-hybrid-kvm", "13-grafana-kubevirt-dashboard.png"))

    for uid, filename in dashboards:
        grafana_page.goto(
            lab_url("grafana", f"/d/{uid}?orgId=1&from=now-15m&to=now&kiosk"),
            wait_until="networkidle",
        )
        grafana_page.wait_for_timeout(5000)
        grafana_page.screenshot(path=str(SCREENSHOTS_DIR / filename), full_page=False)


def test_capture_platform_uis(
    page: Page,
    headlamp_page: Page,
    argocd_context: BrowserContext,
) -> None:
    """Capture fresh screenshots for Bookinfo, Tornjak, Headlamp, Argo CD, and KubeVirt Manager."""
    SCREENSHOTS_DIR.mkdir(parents=True, exist_ok=True)

    # Bookinfo
    page.goto(lab_url("app", "/productpage"), wait_until="networkidle")
    page.wait_for_timeout(1500)
    page.screenshot(path=str(SCREENSHOTS_DIR / "05-bookinfo-demo-app.png"), full_page=False)

    # Tornjak
    page.goto(lab_url("tornjak", "/"), wait_until="networkidle")
    page.wait_for_timeout(2500)
    page.screenshot(path=str(SCREENSHOTS_DIR / "11-tornjak-spire-ui.png"), full_page=False)

    # Headlamp
    headlamp_page.goto(lab_url("headlamp", "/"), wait_until="networkidle")
    headlamp_page.wait_for_timeout(2500)
    headlamp_page.screenshot(path=str(SCREENSHOTS_DIR / "07-headlamp-ui.png"), full_page=False)

    # Argo CD
    argo_page = argocd_context.new_page()
    try:
        argo_page.goto(lab_url("argocd", "/applications"), wait_until="domcontentloaded")
        argo_page.wait_for_timeout(3500)
        argo_page.screenshot(path=str(SCREENSHOTS_DIR / "08-argocd-ui.png"), full_page=False)
        if KVM_ENABLED:
            argo_page.goto(lab_url("argocd", "/settings/clusters"), wait_until="domcontentloaded")
            argo_page.wait_for_timeout(3500)
            argo_page.screenshot(path=str(SCREENSHOTS_DIR / "14-argocd-multicluster-kvm.png"), full_page=False)
    finally:
        argo_page.close()

    # KubeVirt Manager (when KVM stack is up)
    if KVM_ENABLED:
        page.goto(lab_url("kubevirt", "/"), wait_until="networkidle")
        page.wait_for_timeout(3500)
        page.screenshot(path=str(SCREENSHOTS_DIR / "12-kubevirt-manager-ui.png"), full_page=False)
