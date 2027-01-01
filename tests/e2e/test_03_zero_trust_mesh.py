"""Suite 3: Zero-Trust Identity (Tornjak SPIRE) & Service Mesh Topology (Kiali)."""

from __future__ import annotations

from playwright.sync_api import Page

from conftest import lab_url


def test_tornjak_lists_attested_spire_agents_and_entries(page: Page) -> None:
    """Tornjak SPIRE API and UI report >= 3 attested k8s_psat agents and registered workload entries."""
    # Verify Tornjak backend API over HTTPS :8443
    api_resp = page.request.get(lab_url("tornjak-api", "/api/v1/spire/serverinfo", "https"))
    assert api_resp.status == 200
    info = api_resp.json()
    svid_chain = info.get("svid_chain", [])
    assert svid_chain and svid_chain[0]["id"]["trust_domain"] == "lab.local"
    assert info.get("agents_count", 0) >= 3
    assert info.get("entries_count", 0) > 0

    agents_resp = page.request.get(lab_url("tornjak-api", "/api/v1/spire/agents", "https"))
    assert agents_resp.status == 200
    agents = agents_resp.json().get("agents", [])
    assert len(agents) >= 3, f"Expected >= 3 attested SPIRE agents, found {len(agents)}"
    assert all(a.get("attestation_type") == "k8s_psat" for a in agents)

    entries_resp = page.request.get(lab_url("tornjak-api", "/api/v1/spire/entries", "https"))
    assert entries_resp.status == 200
    entries = entries_resp.json().get("entries", [])
    spiffe_ids = [
        f"spiffe://{e['spiffe_id']['trust_domain']}{e['spiffe_id']['path']}"
        for e in entries
        if "spiffe_id" in e
    ]
    assert any("ns/demo-app/sa/bookinfo-productpage" in sid for sid in spiffe_ids), (
        f"Missing Bookinfo productpage SPIFFE ID in Tornjak entries: {spiffe_ids[:10]}"
    )

    # Verify Tornjak UI Agents view renders cleanly
    page.goto(lab_url("tornjak", "/agents", "https"), wait_until="networkidle")
    page.wait_for_timeout(2000)
    assert "lab.local" in page.inner_text("body")
    assert not page._lab_page_errors


def test_kiali_demo_app_mesh_graph_and_mtls(page: Page) -> None:
    """Generate Bookinfo traffic and verify Kiali reports SPIRE-managed demo-app workloads & graph."""
    for _ in range(4):
        r = page.request.get(lab_url("app", "/productpage", "https"))
        assert r.status == 200

    # Verify Kiali v2 clusters workloads API reports demo-app with Istio sidecar + SPIRE identity
    wl_resp = page.request.get(
        lab_url("kiali", "/api/clusters/workloads?namespaces=demo-app", "https")
    )
    assert wl_resp.status == 200
    workloads = {w["name"]: w for w in wl_resp.json().get("workloads", [])}
    for expected in ("productpage-v1", "details-v1", "reviews-v1", "ratings-v1"):
        assert expected in workloads, f"Missing {expected} in Kiali demo-app workloads: {list(workloads)}"
        assert workloads[expected].get("istioSidecar") is True
        assert workloads[expected].get("spireInfo", {}).get("isSpireManaged") is True

    # Verify Kiali Traffic Graph UI loads without errors
    resp = page.goto(
        lab_url(
            "kiali",
            "/console/graph/namespaces/?edges=trafficRate&graphType=versionedApp&namespaces=demo-app&duration=300",
            "https",
        ),
        wait_until="networkidle",
    )
    assert resp is not None and resp.status == 200
    page.wait_for_timeout(4000)
    assert not page._lab_page_errors, f"Kiali JS errors: {page._lab_page_errors}"
