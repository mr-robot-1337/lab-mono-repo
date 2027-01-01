"""Suite 2: Grafana provisioned dashboards, zero panel errors, and Loki/Tempo Explore wiring."""

from __future__ import annotations

import pytest
from playwright.sync_api import Page

from conftest import KVM_ENABLED, lab_url, prom_query


def _assert_dashboard_healthy(page: Page, uid: str, expected_title_fragment: str) -> str:
    resp = page.goto(
        lab_url("grafana", f"/d/{uid}?orgId=1&from=now-15m&to=now"),
        wait_until="networkidle",
    )
    assert resp is not None and resp.status == 200
    page.wait_for_timeout(5000)

    # Ensure zero Grafana panel error icons
    err_icons = page.locator('[data-testid="data-testid Panel status error"], .panel-info-corner--error')
    assert err_icons.count() == 0, f"Found {err_icons.count()} error panels on dashboard {uid}"

    body = page.inner_text("body")
    assert expected_title_fragment in body, f"Expected '{expected_title_fragment}' on dashboard {uid}"
    assert not page._lab_page_errors, f"Uncaught JS errors on {uid}: {page._lab_page_errors}"
    return body


def test_pqc_tls_dashboard_shows_100_percent_adoption(grafana_page: Page) -> None:
    """PQC TLS 1.3 dashboard renders with zero error panels and active X25519MLKEM768 metrics."""
    _assert_dashboard_healthy(grafana_page, "pqc-tls-overview", "Post-Quantum TLS")

    # Verify live Prometheus backing metrics: >0 PQC handshakes and 0 legacy TLS 1.2
    pqc_res = prom_query('sum(envoy_cluster_ssl_curves_X25519MLKEM768) + sum(envoy_listener_ssl_curves_X25519MLKEM768)')
    pqc_val = float(pqc_res[0]["value"][1]) if pqc_res else 0.0
    assert pqc_val > 0, f"Expected >0 X25519MLKEM768 handshakes, got {pqc_val}"

    tls12_res = prom_query('sum(envoy_listener_ssl_versions_TLSv1_2) or vector(0)')
    tls12_val = float(tls12_res[0]["value"][1]) if tls12_res else 0.0
    assert tls12_val == 0, f"Expected 0 legacy TLSv1.2 handshakes, got {tls12_val}"


def test_spire_mtls_dashboard_loads_live_telemetry(grafana_page: Page) -> None:
    """SPIFFE/SPIRE STRICT mTLS dashboard renders with active SPIRE agents and mTLS traffic."""
    _assert_dashboard_healthy(grafana_page, "spire-mtls-lab", "SPIFFE / SPIRE")

    spire_res = prom_query('count({__name__=~"spire_.*"})')
    assert spire_res and int(spire_res[0]["value"][1]) > 0


def test_security_posture_dashboard_shows_trivy_and_tetragon(grafana_page: Page) -> None:
    """Security Posture dashboard renders Trivy CVE/ConfigAudit panels (and Tetragon when KVM active)."""
    body = _assert_dashboard_healthy(grafana_page, "security-posture-lab", "Security Posture")
    assert "Critical Image CVEs (Trivy)" in body
    assert "ConfigAudit Findings (Trivy)" in body
    assert "Tetragon eBPF Events (local-kvm)" in body

    trivy_res = prom_query('count({__name__=~"trivy_.*"})')
    assert trivy_res and int(trivy_res[0]["value"][1]) > 0

    if KVM_ENABLED:
        tet_res = prom_query('count({__name__=~"tetragon_.*",cluster="local-kvm"})')
        assert tet_res and int(tet_res[0]["value"][1]) > 0


def test_grafana_explore_loki_and_tempo_datasources_available(grafana_page: Page) -> None:
    """Grafana Explore opens cleanly with Loki and Tempo datasources selectable."""
    resp = grafana_page.goto(lab_url("grafana", "/explore"), wait_until="networkidle")
    assert resp is not None and resp.status == 200
    grafana_page.wait_for_timeout(2000)

    # Query Grafana's datasources API from within the authenticated browser context
    ds_list = grafana_page.evaluate(
        """async () => {
            const r = await fetch('/api/datasources');
            return await r.json();
        }"""
    )
    uids = {d["uid"]: d["type"] for d in ds_list}
    for required in ("prometheus", "loki", "tempo"):
        assert required in uids, f"Missing datasource {required}: {uids}"
