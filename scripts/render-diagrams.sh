#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIAGRAM_DIR="${ROOT_DIR}/docs/diagrams"

if [[ -z "${DOCKER_HOST:-}" && -S "/run/user/$(id -u)/docker.sock" ]]; then
  export DOCKER_HOST="unix:///run/user/$(id -u)/docker.sock"
fi

if ! compgen -G "${DIAGRAM_DIR}/*.mmd" >/dev/null; then
  echo "No .mmd diagram files found under ${DIAGRAM_DIR}"
  exit 0
fi

echo "==> Rendering Mermaid diagrams in ${DIAGRAM_DIR} to GitHub-Mobile-compatible PNGs..."

docker run --rm \
  -v "${DIAGRAM_DIR}:/diagrams:rw,z" \
  mcr.microsoft.com/playwright/python:v1.49.0-noble \
  bash -euo pipefail -c '
    pip install -q --break-system-packages playwright==1.49.0
    python3 - <<PY
import glob, json, os
from pathlib import Path
from playwright.sync_api import sync_playwright

mmd_files = sorted(glob.glob("/diagrams/*.mmd"))

with sync_playwright() as p:
    browser = p.chromium.launch(headless=True, args=["--no-sandbox", "--disable-dev-shm-usage"])
    page = browser.new_page(viewport={"width": 1400, "height": 1800}, device_scale_factor=2)

    for mmd_path in mmd_files:
        src = Path(mmd_path).read_text(encoding="utf-8")
        out_png = str(Path(mmd_path).with_suffix(".png"))
        html = f"""<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8" />
  <style>
    body {{
      margin: 0;
      padding: 28px;
      background: #0d1117;
      display: inline-block;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif;
    }}
    #wrap {{
      background: #161b22;
      border: 1px solid #30363d;
      border-radius: 12px;
      padding: 24px 28px;
      display: inline-block;
    }}
  </style>
</head>
<body>
  <div id="wrap"><div id="graph"></div></div>
  <script type="module">
    import mermaid from "https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.esm.min.mjs";
    mermaid.initialize({{
      startOnLoad: false,
      theme: "dark",
      flowchart: {{
        useMaxWidth: false,
        htmlLabels: false,
        curve: "basis",
        nodeSpacing: 36,
        rankSpacing: 46,
        padding: 14
      }},
      themeVariables: {{
        background: "#161b22",
        primaryColor: "#1f2937",
        primaryTextColor: "#f0f6fc",
        primaryBorderColor: "#58a6ff",
        lineColor: "#8b949e",
        secondaryColor: "#21262d",
        tertiaryColor: "#0d1117",
        clusterBkg: "#0d1117",
        clusterBorder: "#30363d",
        edgeLabelBackground: "#161b22",
        fontSize: "15px"
      }}
    }});
    const code = {json.dumps(src)};
    const {{ svg }} = await mermaid.render("diagram", code);
    document.getElementById("graph").innerHTML = svg;
    window.__RENDER_DONE__ = true;
  </script>
</body>
</html>"""
        page.set_content(html, wait_until="networkidle")
        page.wait_for_function("window.__RENDER_DONE__ === true", timeout=30000)
        page.locator("#wrap").screenshot(path=out_png)
        print(f"  [OK] Rendered {os.path.basename(mmd_path)} -> {os.path.basename(out_png)}")
    browser.close()
PY
  '
