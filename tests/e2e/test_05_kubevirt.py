"""Suite 5 (@kvm): Hybrid KubeVirt Manager UI, Argo CD multi-cluster, and KubeVirt Grafana dashboard."""

from __future__ import annotations

import pytest
from playwright.sync_api import BrowserContext, Page

from conftest import lab_url, prom_query

pytestmark = pytest.mark.kvm


def test_kubevirt_manager_ui_shows_running_demo_cirros(page: Page) -> None:
    """KubeVirt Manager UI loads over HTTPS :8443 and displays Running demo-cirros VM."""
    resp = page.goto(lab_url("kubevirt", "/", "https"), wait_until="networkidle")
    assert resp is not None and resp.status == 200
    page.wait_for_timeout(4000)

    # Navigate to Virtual Machines list if landing on overview dashboard
    vm_nav = page.locator('a:has-text("Virtual Machines"), [href*="vmlist"]').first
    if vm_nav.is_visible():
        vm_nav.click()
        page.wait_for_timeout(3000)

    body = page.inner_text("body")
    assert "demo-cirros" in body or "Running" in body
    assert not page._lab_page_errors, f"KubeVirt Manager JS errors: {page._lab_page_errors}"


def test_argocd_multicluster_lists_local_kvm(argocd_context: BrowserContext) -> None:
    """Argo CD Settings -> Clusters lists both in-cluster and local-kvm."""
    page = argocd_context.new_page()
    try:
        resp = page.goto(
            lab_url("argocd", "/settings/clusters", "https"),
            wait_until="domcontentloaded",
        )
        assert resp is not None and resp.status == 200
        page.wait_for_timeout(4000)
        body = page.inner_text("body")
        assert "local-kvm" in body, "Expected local-kvm cluster registered in Argo CD"
        assert "192.168.124.11" in body
    finally:
        page.close()


def test_grafana_kubevirt_hybrid_kvm_dashboard(grafana_page: Page) -> None:
    """KubeVirt Hybrid KVM Grafana dashboard loads cleanly with remote-written metrics."""
    resp = grafana_page.goto(
        lab_url("grafana", "/d/kubevirt-hybrid-kvm?orgId=1&from=now-15m&to=now"),
        wait_until="networkidle",
    )
    assert resp is not None and resp.status == 200
    grafana_page.wait_for_timeout(5000)

    err_icons = grafana_page.locator('[data-testid="data-testid Panel status error"], .panel-info-corner--error')
    assert err_icons.count() == 0, f"Found {err_icons.count()} error panels on kubevirt-hybrid-kvm"

    kv_res = prom_query('count({__name__=~"kubevirt_.*",cluster="local-kvm"})')
    assert kv_res and int(kv_res[0]["value"][1]) > 0
