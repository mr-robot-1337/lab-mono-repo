"""Suite 4: Cloud-Native Security Posture — Trivy Operator (k3d) & Tetragon eBPF (local-kvm)."""

from __future__ import annotations

import pytest
from playwright.sync_api import Page

from conftest import lab_url, prom_query


def test_trivy_operator_reports_visible_in_prometheus_and_headlamp(headlamp_page: Page) -> None:
    """Trivy Operator emits VulnerabilityReport & ConfigAuditReport metrics and CRDs in Headlamp."""
    vuln_res = prom_query("sum(trivy_image_vulnerabilities)")
    assert vuln_res and float(vuln_res[0]["value"][1]) > 0, "Expected >0 Trivy image vulnerabilities"

    audit_res = prom_query("sum(trivy_resource_configaudits)")
    assert audit_res and float(audit_res[0]["value"][1]) > 0, "Expected >0 Trivy ConfigAudit findings"

    # Verify Trivy Operator CRDs appear in Headlamp Custom Resource Definitions view
    headlamp_page.goto(
        lab_url("headlamp", "/c/main/crds", "https"),
        wait_until="networkidle",
    )
    headlamp_page.wait_for_timeout(3000)
    body = headlamp_page.inner_text("body")
    assert "VulnerabilityReport" in body or "aquasecurity.github.io" in body or "vulnerabilityreports" in body


@pytest.mark.kvm
def test_tetragon_ebpf_policies_and_kprobe_detections_in_grafana(grafana_page: Page) -> None:
    """Tetragon reports loaded TracingPolicies on both KVM nodes and live eBPF runtime events."""
    loaded_res = prom_query('sum(tetragon_tracingpolicy_loaded{cluster="local-kvm",state="enabled"})')
    loaded_nodes = int(float(loaded_res[0]["value"][1])) if loaded_res else 0
    assert loaded_nodes >= 2, f"Expected TracingPolicy enabled on >= 2 KVM nodes, got {loaded_nodes}"

    events_res = prom_query('sum(tetragon_events_total{cluster="local-kvm"})')
    total_events = int(float(events_res[0]["value"][1])) if events_res else 0
    assert total_events > 0, f"Expected >0 Tetragon eBPF events, got {total_events}"

    # Verify live rendering on the unified Security Posture dashboard
    grafana_page.goto(
        lab_url("grafana", "/d/security-posture-lab?orgId=1&from=now-15m&to=now"),
        wait_until="networkidle",
    )
    grafana_page.wait_for_timeout(4000)
    body = grafana_page.inner_text("body")
    assert "Tetragon Kprobe Policy Detections" in body
    assert "Active Tetragon TracingPolicies" in body
    assert not grafana_page._lab_page_errors
