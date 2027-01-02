#!/usr/bin/env python3
"""Benchmark Post-Quantum Hybrid TLS 1.3 (X25519MLKEM768) vs Classical TLS 1.3 (X25519, P-384)
directly against the live lab (Istio HTTPS Ingress :8443, Bookinfo mesh, K3s APIs, and OpenSSL CPU).

Requirements:
  - Running k3d lab (`make up`) with `pqc_mode = "hybrid"`
  - OpenSSL 3.5+ and curl built against OpenSSL 3.5+ (supporting X25519MLKEM768)
"""

from __future__ import annotations

import argparse
import concurrent.futures
import json
import math
import os
import re
import socket
import statistics
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CA_CERT = Path(os.environ.get("LAB_CA_CERT", str(ROOT / ".state/lab-ingress-ca.crt")))
K3D_KUBE = Path(os.environ.get("KUBECONFIG", str(ROOT / ".state/kubeconfig-local.yaml")))


def pct(values: list[float], p: float) -> float:
    s = sorted(values)
    if not s:
        return 0.0
    k = (len(s) - 1) * (p / 100.0)
    f = math.floor(k)
    c = math.ceil(k)
    if f == c:
        return s[int(k)]
    return s[f] * (c - k) + s[c] * (k - f)


def fmt_stats(values_ms: list[float]) -> dict[str, float]:
    return {
        "n": len(values_ms),
        "mean_ms": round(statistics.mean(values_ms), 3),
        "p50_ms": round(pct(values_ms, 50), 3),
        "p95_ms": round(pct(values_ms, 95), 3),
        "p99_ms": round(pct(values_ms, 99), 3),
        "min_ms": round(min(values_ms), 3),
        "max_ms": round(max(values_ms), 3),
    }


def tcp_reachable(host: str, port: int, timeout: float = 1.5) -> bool:
    try:
        with socket.create_connection((host, port), timeout=timeout):
            return True
    except OSError:
        return False


def verify_negotiated_group(
    host: str, port: int, group: str, sni: str | None = None, ca: Path | None = None
) -> tuple[str, int, int]:
    """Verify exact negotiated TLS 1.3 group and capture raw handshake bytes via openssl s_client."""
    cmd = ["openssl", "s_client", "-connect", f"{host}:{port}", "-groups", group, "-tls1_3"]
    if sni:
        cmd += ["-servername", sni]
    if ca and ca.exists():
        cmd += ["-CAfile", str(ca)]
    proc = subprocess.run(cmd, input="", capture_output=True, text=True, timeout=15)
    out = proc.stdout + "\n" + proc.stderr
    m_grp = re.search(r"Negotiated TLS1\.3 group:\s*(\S+)", out)
    if m_grp:
        neg = m_grp.group(1)
    else:
        m_key = re.search(r"Server Temp Key:\s*([^,\n]+)", out)
        neg = m_key.group(1).strip() if m_key else group
    m_bytes = re.search(r"SSL handshake has read (\d+) bytes and written (\d+) bytes", out)
    rx = int(m_bytes.group(1)) if m_bytes else 0
    tx = int(m_bytes.group(2)) if m_bytes else 0
    return neg, rx, tx


def curl_single_cold(
    url: str, curve: str, ca: Path | None = None, insecure: bool = False
) -> tuple[float, float, float, int]:
    """Perform one fresh TLS 1.3 handshake + HTTP request and return (tls_ms, ttfb_ms, total_ms, code)."""
    cmd = [
        "curl", "-sS", "-o", "/dev/null",
        "--tlsv1.3", "--tls-max", "1.3",
        "--curves", curve,
        "--no-keepalive",
        "-H", "Connection: close",
        "-w", "%{time_connect} %{time_appconnect} %{time_starttransfer} %{time_total} %{http_code}",
    ]
    if ca and ca.exists():
        cmd += ["--cacert", str(ca)]
    elif insecure:
        cmd += ["-k"]
    cmd.append(url)
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=15)
    if proc.returncode != 0:
        raise RuntimeError(f"curl failed ({curve} -> {url}): {proc.stderr.strip()}")
    parts = proc.stdout.strip().split()
    t_conn, t_app, t_ttfb, t_tot = map(float, parts[:4])
    code = int(parts[4])
    tls_ms = max(0.0, (t_app - t_conn) * 1000.0)
    return tls_ms, t_ttfb * 1000.0, t_tot * 1000.0, code


def bench_cold_sequential(
    url: str, curve: str, n: int, ca: Path | None = None, insecure: bool = False
) -> dict:
    for _ in range(3):
        curl_single_cold(url, curve, ca=ca, insecure=insecure)
    tls_list, ttfb_list, tot_list = [], [], []
    for _ in range(n):
        tls_ms, ttfb_ms, tot_ms, code = curl_single_cold(url, curve, ca=ca, insecure=insecure)
        if code not in (200, 401, 403):
            raise RuntimeError(f"Unexpected HTTP {code} for {url}")
        tls_list.append(tls_ms)
        ttfb_list.append(ttfb_ms)
        tot_list.append(tot_ms)
    return {
        "tls_handshake": fmt_stats(tls_list),
        "ttfb": fmt_stats(ttfb_list),
        "total": fmt_stats(tot_list),
    }


def bench_warm_keepalive(url: str, curve: str, n: int, ca: Path) -> dict:
    """Send N HTTP requests over ONE persistent TLS 1.3 connection via curl URL globbing."""
    glob_url = f"{url}?bench=[1-{n}]"
    cmd = [
        "curl", "-sS",
        "--tlsv1.3", "--tls-max", "1.3",
        "--curves", curve,
        "--cacert", str(ca),
        "-w", "%{num_connects} %{time_appconnect} %{time_starttransfer} %{time_total} %{http_code}\n",
        "-o", "/dev/null",
        glob_url,
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    if proc.returncode != 0:
        raise RuntimeError(f"curl keepalive failed ({curve}): {proc.stderr.strip()}")
    lines = [line.strip() for line in proc.stdout.strip().splitlines() if line.strip()]
    reused_totals = []
    connects = 0
    for idx, line in enumerate(lines):
        nc, _app, _ttfb, tot, _code = line.split()
        connects += int(nc)
        if idx >= 1:
            reused_totals.append(float(tot) * 1000.0)
    return {
        "total_requests": len(lines),
        "tcp_tls_connects": connects,
        "warm_req_total": fmt_stats(reused_totals),
    }


def bench_concurrent_handshakes(
    url: str, curve: str, total_reqs: int, workers: int, ca: Path
) -> dict:
    tls_list, tot_list = [], []
    t0 = time.perf_counter()
    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as ex:
        futs = [ex.submit(curl_single_cold, url, curve, ca, False) for _ in range(total_reqs)]
        for f in concurrent.futures.as_completed(futs):
            tls_ms, _ttfb, tot_ms, code = f.result()
            if code != 200:
                raise RuntimeError(f"Unexpected HTTP {code} during concurrent test")
            tls_list.append(tls_ms)
            tot_list.append(tot_ms)
    elapsed = time.perf_counter() - t0
    return {
        "total_reqs": total_reqs,
        "workers": workers,
        "elapsed_s": round(elapsed, 3),
        "rps": round(total_reqs / elapsed, 1),
        "tls_handshake": fmt_stats(tls_list),
        "total": fmt_stats(tot_list),
    }


def get_ingress_ssl_curves() -> dict[str, int]:
    pod = subprocess.check_output(
        [
            "kubectl", "--kubeconfig", str(K3D_KUBE), "-n", "istio-system",
            "get", "pod", "-l", "gateway.networking.k8s.io/gateway-name=istio-ingress",
            "-o", "jsonpath={.items[0].metadata.name}",
        ],
        text=True,
    ).strip()
    stats = subprocess.check_output(
        [
            "kubectl", "--kubeconfig", str(K3D_KUBE), "-n", "istio-system",
            "exec", pod, "--",
            "curl", "-fsS", "http://127.0.0.1:15000/stats/prometheus",
        ],
        text=True,
    )
    counts: dict[str, int] = {}
    for line in stats.splitlines():
        if line.startswith("envoy_listener_ssl_curves_") and "0.0.0.0_443" in line:
            m = re.match(r"envoy_listener_ssl_curves_([A-Za-z0-9_]+)\{.*\}\s+(\d+)", line)
            if m:
                curve = m.group(1)
                counts[curve] = counts.get(curve, 0) + int(m.group(2))
    return counts


def bench_openssl_primitives() -> str:
    proc = subprocess.run(
        ["openssl", "speed", "-seconds", "1", "ML-KEM-768", "X25519MLKEM768", "ecdhx25519", "ecdhp384", "ecdsap384"],
        capture_output=True, text=True, timeout=30,
    )
    return proc.stdout.strip()


def print_summary(report: dict) -> None:
    print("\n=== PQC (X25519MLKEM768) vs Classical (X25519 / P-384) Lab Benchmark ===\n")

    w = report["wire_handshake_bytes"]
    c = report["cold_ingress_health"]
    warm = report["warm_keepalive"]
    conc = report["concurrent_ingress"]

    print("1. Istio HTTPS Ingress (:8443 -> grafana.lab.localhost/api/health)")
    print(f"{'Metric':<36} {'X25519MLKEM768':>18} {'X25519':>16} {'P-384':>16}")
    print("-" * 88)
    print(
        f"{'Wire handshake bytes (total)':<36} "
        f"{w['X25519MLKEM768']['total_bytes']:>16} B "
        f"{w['X25519']['total_bytes']:>14} B "
        f"{w['P-384']['total_bytes']:>14} B"
    )
    print(
        f"{'Cold TLS handshake mean / p50 (ms)':<36} "
        f"{c['X25519MLKEM768']['tls_handshake']['mean_ms']:>7.2f} / {c['X25519MLKEM768']['tls_handshake']['p50_ms']:<7.2f} "
        f"{c['X25519']['tls_handshake']['mean_ms']:>6.2f} / {c['X25519']['tls_handshake']['p50_ms']:<6.2f} "
        f"{c['P-384']['tls_handshake']['mean_ms']:>6.2f} / {c['P-384']['tls_handshake']['p50_ms']:<6.2f}"
    )
    print(
        f"{'Warm keep-alive mean / p50 (ms)':<36} "
        f"{warm['X25519MLKEM768']['warm_req_total']['mean_ms']:>7.2f} / {warm['X25519MLKEM768']['warm_req_total']['p50_ms']:<7.2f} "
        f"{warm['X25519']['warm_req_total']['mean_ms']:>6.2f} / {warm['X25519']['warm_req_total']['p50_ms']:<6.2f} "
        f"{warm['P-384']['warm_req_total']['mean_ms']:>6.2f} / {warm['P-384']['warm_req_total']['p50_ms']:<6.2f}"
    )
    print(
        f"{'Concurrent fresh handshakes (req/s)':<36} "
        f"{conc['X25519MLKEM768']['rps']:>14.1f} r/s "
        f"{conc['X25519']['rps']:>12.1f} r/s "
        f"{conc['P-384']['rps']:>12.1f} r/s"
    )
    print(f"\nVerified Envoy Ingress curve deltas: {report['envoy_ingress_curve_deltas']}")

    print("\n2. Full Mesh App & K3s Control-Plane APIs (cold TLS handshake mean / p50 ms)")
    b = report["bookinfo_e2e"]
    print(
        f"  Bookinfo E2E (:8443)  X25519MLKEM768={b['X25519MLKEM768']['tls_handshake']['mean_ms']:.2f}/{b['X25519MLKEM768']['tls_handshake']['p50_ms']:.2f} ms"
        f"  vs  X25519={b['X25519']['tls_handshake']['mean_ms']:.2f}/{b['X25519']['tls_handshake']['p50_ms']:.2f} ms"
    )
    for label, data in report["k3s_apis"].items():
        print(
            f"  {label:<20}  X25519MLKEM768={data['X25519MLKEM768']['tls_handshake']['mean_ms']:.2f}/{data['X25519MLKEM768']['tls_handshake']['p50_ms']:.2f} ms"
            f"  vs  X25519={data['X25519']['tls_handshake']['mean_ms']:.2f}/{data['X25519']['tls_handshake']['p50_ms']:.2f} ms"
        )


def main() -> None:
    parser = argparse.ArgumentParser(description="Benchmark PQC (X25519MLKEM768) vs classical TLS 1.3 against the lab.")
    parser.add_argument("--cold-n", type=int, default=100, help="Cold sequential handshakes per curve on Ingress (default: 100)")
    parser.add_argument("--warm-n", type=int, default=100, help="Keep-alive requests per curve (default: 100)")
    parser.add_argument("--concurrent-n", type=int, default=500, help="Concurrent fresh handshakes per curve (default: 500)")
    parser.add_argument("--workers", type=int, default=10, help="Concurrent worker threads (default: 10)")
    parser.add_argument("--api-n", type=int, default=50, help="Cold handshakes for Bookinfo & K3s APIs (default: 50)")
    parser.add_argument("--skip-kvm", action="store_true", help="Skip benchmarking the optional KVM K3s API (:6443)")
    parser.add_argument("--output", type=Path, default=None, help="Optional path to write full JSON results")
    parser.add_argument("--json", action="store_true", help="Print raw JSON to stdout instead of summary table")
    args = parser.parse_args()

    if not CA_CERT.exists():
        print(f"ERROR: Missing Lab Ingress CA at {CA_CERT}. Run 'make up' first.", file=sys.stderr)
        sys.exit(1)

    report: dict = {}
    curves = ["X25519MLKEM768", "X25519", "P-384"]
    ingress_url = "https://grafana.lab.localhost:8443/api/health"
    app_url = "https://app.lab.localhost:8443/productpage"

    print("1/7 Benchmarking host OpenSSL CPU primitives...", file=sys.stderr)
    report["openssl_primitives"] = bench_openssl_primitives()

    print("2/7 Measuring negotiated TLS 1.3 groups & wire handshake bytes (:8443)...", file=sys.stderr)
    report["wire_handshake_bytes"] = {
        c: dict(
            zip(
                ("negotiated", "rx_bytes", "tx_bytes"),
                verify_negotiated_group("127.0.0.1", 8443, c, sni="grafana.lab.localhost", ca=CA_CERT),
            )
        )
        for c in curves
    }
    for entry in report["wire_handshake_bytes"].values():
        entry["total_bytes"] = entry["rx_bytes"] + entry["tx_bytes"]

    print(f"3/7 Running {args.cold_n}x sequential cold TLS 1.3 handshakes per curve...", file=sys.stderr)
    before_curves = get_ingress_ssl_curves()
    report["cold_ingress_health"] = {
        c: bench_cold_sequential(ingress_url, c, n=args.cold_n, ca=CA_CERT) for c in curves
    }

    print(f"4/7 Running {args.warm_n}x warm keep-alive requests per curve...", file=sys.stderr)
    report["warm_keepalive"] = {
        c: bench_warm_keepalive(ingress_url, c, n=args.warm_n, ca=CA_CERT) for c in curves
    }

    print(f"5/7 Running {args.concurrent_n}x concurrent fresh handshakes (@ {args.workers} workers) per curve...", file=sys.stderr)
    report["concurrent_ingress"] = {
        c: bench_concurrent_handshakes(ingress_url, c, total_reqs=args.concurrent_n, workers=args.workers, ca=CA_CERT)
        for c in curves
    }
    after_curves = get_ingress_ssl_curves()
    report["envoy_ingress_curve_deltas"] = {
        k: after_curves.get(k, 0) - before_curves.get(k, 0)
        for k in sorted(set(before_curves) | set(after_curves))
    }

    print(f"6/7 Running {args.api_n}x cold end-to-end Bookinfo requests...", file=sys.stderr)
    report["bookinfo_e2e"] = {
        c: bench_cold_sequential(app_url, c, n=args.api_n, ca=CA_CERT) for c in ("X25519MLKEM768", "X25519")
    }

    print(f"7/7 Running {args.api_n}x cold K3s control-plane API handshakes...", file=sys.stderr)
    api_targets = [("k3d_api_6550", "127.0.0.1", 6550)]
    if not args.skip_kvm and tcp_reachable("192.168.124.11", 6443):
        api_targets.append(("kvm_api_6443", "192.168.124.11", 6443))
    report["k3s_apis"] = {
        label: {
            c: bench_cold_sequential(f"https://{host}:{port}/version", c, n=args.api_n, insecure=True)
            for c in ("X25519MLKEM768", "X25519")
        }
        for label, host, port in api_targets
    }

    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
        print(f"Saved raw benchmark JSON to {args.output}", file=sys.stderr)

    if args.json:
        print(json.dumps(report, indent=2))
    else:
        print_summary(report)


if __name__ == "__main__":
    main()
