---
description: Repository rules for lab-mono-repo enforced across all future changes.
---

# Repository Rules (`lab-mono-repo`)

## Diagrams (GitHub Mobile Compatibility)
- **Never embed inline Mermaid fenced code blocks** inside `README.md` or any Markdown file under `docs/`. The GitHub Mobile app does not reliably render inline Mermaid code blocks.
- Instead, store all diagram sources as `docs/diagrams/<name>.mmd` (using `flowchart TD` vertical layouts and plain text without HTML `<br/>` tags), run `make diagrams` (`scripts/render-diagrams.sh`) to pre-render crisp dark-theme PNGs at `docs/diagrams/<name>.png`, visually inspect the rendered PNGs, and embed them with standard Markdown image syntax (`![...](docs/diagrams/<name>.png)`).
- This rule is also enforced automatically by `make test` (`scripts/run-unit-tests.sh`).

## Secrets & Toolchain
- Never hardcode passwords, tokens, or private keys anywhere in code, tests, or docs; always keep `make secrets` (Betterleaks) green.
- Pin new CLI tools in `mise.toml` and refresh `mise.lock` (`make lock`).
- Keep `make test` passing (Terraform `fmt`, `terraform test`, `helm lint`, Terragrunt stack validation, Betterleaks, and diagram checks) before committing.
