# secure-ai-codegen-template

[![License: Apache 2.0](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](LICENSE)
[![pre-commit](https://img.shields.io/badge/pre--commit-enabled-FAB040.svg?logo=pre-commit&logoColor=white)](.pre-commit-config.yaml)
[![Semgrep](https://img.shields.io/badge/semgrep-v1.95.0-0e7490.svg)](https://semgrep.dev)
[![Bearer](https://img.shields.io/badge/bearer-v1.49.0-6366f1.svg)](https://github.com/Bearer/bearer)
[![Gitleaks](https://img.shields.io/badge/gitleaks-v8.21.2-ef4444.svg)](https://github.com/gitleaks/gitleaks)
[![Trivy](https://img.shields.io/badge/trivy-latest-1904da.svg)](https://aquasecurity.github.io/trivy/)

> **A drop-in pre-commit + CI pipeline that keeps "vibe coding" safe.** Semgrep + Bearer + Trivy + Gitleaks layered on top of custom AI-generation rules, with an `.cursorrules` contract for the IDE-side agent. Fork, copy four files, set three secrets, and every PR runs a five-job scan chain.

Companion article: [Vibe coding seguro: pipeline de QA](https://numoru.com/en/contributions/vibe-coding-seguro-pipeline-qa).

---

## Why

AI-generated code ships faster than humans can audit. Left alone, it regresses in predictable ways: hardcoded API keys, missing timeouts, f-string SQL, missing idempotency, `except: pass`. This template encodes those failure modes twice — as IDE rules the coding agent must follow (`.cursorrules`), and as scanners that reject the commit if the agent ignored them.

Two layers of defence:

1. **Local pre-commit** (`.pre-commit-config.yaml`) — fails the commit on any critical/high finding.
2. **GitHub Actions** (`.github/workflows/secure-ai-gen.yml`) — runs four scanners in parallel jobs on every PR.

---

## Scanner matrix

| Scanner | Stage | Catches | Blocks on | Complementary / overlap |
|---|---|---|---|---|
| **Semgrep** v1.95.0 | pre-commit + CI | OWASP Top 10, secrets patterns, CI misuse, custom `ai-gen-rules.yml` (4 rules below) | `--error` on any ERROR finding | Overlaps with Bearer on SQL/concat; unique on custom AI patterns |
| **Bearer** v1.49.0 | pre-commit + CI | Sensitive data flows, dataflow-based PII leaks | `--fail-on-severity=critical,high` | Unique: data-flow, not pattern match |
| **Trivy** (action `@master`) | CI only | Filesystem vulns: deps (CVEs), IaC misconfigs, secrets in images | `exit-code: "1"` on `CRITICAL,HIGH` | Unique on SCA / container scan |
| **Gitleaks** v8.21.2 | pre-commit + CI | Committed secrets via regex / entropy | non-zero exit on any leak | Overlap with Semgrep `p/secrets`; unique on historical scan (`fetch-depth: 0`) |
| **forbidden-patterns.sh** | pre-commit only | `except: pass`, `console.log("DEBUG`, `print("DEBUG` | exits 1 on any match | Cheap line-scan safety net |

SonarQube is wired as an opt-in next layer — provide `SONAR_TOKEN` + `SONAR_HOST_URL` as secrets and add the standard `sonarsource/sonarqube-scan-action` step to the workflow.

---

## Fork & use

```bash
git clone https://github.com/numoru-ia/secure-ai-codegen-template.git
cd secure-ai-codegen-template
cp .cursorrules               ~/project/
cp -r .semgrep                ~/project/
cp .pre-commit-config.yaml    ~/project/
cp -r .github                 ~/project/
cp scripts/forbidden_patterns.sh ~/project/scripts/ && chmod +x ~/project/scripts/forbidden_patterns.sh
cd ~/project
pre-commit install
```

Set the following **GitHub Actions secrets**: `LITELLM_MASTER_KEY` (for any LLM-driven steps you add, e.g. Promptfoo/DSPy), `SONAR_TOKEN`, `SONAR_HOST_URL`.

---

## Pipeline

```mermaid
flowchart LR
    Dev[Developer + AI coding agent<br/>bound by .cursorrules]
    Dev -->|git commit| Pre[pre-commit hooks]
    subgraph Pre["pre-commit (.pre-commit-config.yaml)"]
        G[Gitleaks v8.21.2]
        S[Semgrep v1.95.0<br/>p/owasp-top-ten + p/secrets + .semgrep/ai-gen-rules.yml]
        B[Bearer v1.49.0<br/>critical,high block]
        F[forbidden_patterns.sh]
    end
    Pre -->|all pass| Push[git push]
    Push --> PR[GitHub Pull Request]
    PR --> CI[.github/workflows/secure-ai-gen.yml]
    subgraph CI["CI fan-out (parallel jobs)"]
        C1[job: semgrep]
        C2[job: bearer]
        C3[job: trivy]
        C4[job: gitleaks]
    end
    CI -->|all green| Merge[✅ merge allowed]
    CI -->|any red| Block[❌ PR blocked]

    style Dev fill:#fef3c7,stroke:#d97706
    style Merge fill:#dcfce7,stroke:#16a34a
    style Block fill:#fee2e2,stroke:#dc2626
```

### PR lifecycle — state diagram

```mermaid
stateDiagram-v2
    [*] --> Draft: developer opens PR
    Draft --> PreCommit: local `git commit`
    PreCommit --> Blocked: any hook fails
    PreCommit --> Pushed: all hooks pass
    Pushed --> Scanning: GitHub Actions runs 4 jobs in parallel
    Scanning --> Findings: any scanner reports findings
    Findings --> Triage: severity ≥ HIGH → blocking
    Triage --> Fixing: dev edits + recommits
    Fixing --> PreCommit
    Scanning --> AllGreen: everything passes
    AllGreen --> Merged
    Blocked --> Fixing
    Merged --> [*]
```

### Commit → merge — sequence

```mermaid
sequenceDiagram
    autonumber
    participant Dev as Developer
    participant Git as Local git
    participant PC as pre-commit
    participant GH as GitHub
    participant CI as Actions (secure-ai-gen)
    participant PR as PR UI

    Dev->>Git: git commit -m "feat: ..."
    Git->>PC: hooks run
    par pre-commit scan fan-out
        PC->>PC: gitleaks v8.21.2
        PC->>PC: semgrep v1.95.0 (owasp + secrets + ai-gen-rules)
        PC->>PC: bearer v1.49.0 (critical,high)
        PC->>PC: forbidden_patterns.sh
    end
    PC-->>Git: exit 0
    Git->>GH: git push
    GH->>CI: trigger on: pull_request
    par CI job fan-out
        CI->>CI: semgrep
        CI->>CI: bearer
        CI->>CI: trivy (fs, CRITICAL,HIGH, exit 1)
        CI->>CI: gitleaks (fetch-depth 0)
    end
    CI-->>PR: checks ✅ / ❌
    PR-->>Dev: merge or block
```

---

## Custom AI-generation rules (`.semgrep/ai-gen-rules.yml`)

| Rule ID | Severity | What it catches |
|---|---|---|
| `hardcoded-api-key` | ERROR | `api_key = "sk-…"`, `"pk_live_…"`, `ANTHROPIC_API_KEY = "sk-ant-…"` across Python / JS / TS / Go |
| `llm-without-timeout` | WARNING | `openai.ChatCompletion.create(...)` / `anthropic.messages.create(...)` without timeout |
| `sql-string-concat` | ERROR | `cursor.execute(f"SELECT ... {VAR}…")` / Go `conn.Exec("SELECT ..." + VAR + ...)` |
| `agent-tool-no-idempotency` | WARNING | `@tool def fn(...)` that does not accept `operation_id` |

---

## `.cursorrules` — the agent-side contract

| # | Rule |
|---|---|
| 1 | Never hardcode API keys; use env vars via pydantic settings / viper / dotenv. |
| 2 | Every LLM call must have a timeout ≤ 30s and retry with backoff. |
| 3 | User input must not be concatenated into system prompts; use delimiters. |
| 4 | Functions with external side effects must accept `operation_id: str` for idempotency. |
| 5 | SQL must use parameters; never f-string or string concat. |
| 6 | Every public function needs tests; minimum coverage 70%. |
| 7 | Python: never `except: pass`. Go: never ignore `err` silently. |
| 8 | Logs must not include PII in plaintext; hash email and phone. |

These rules live next to the code so Cursor / Claude Code / any IDE-side agent is prompted with them on every edit.

---

## Configuration

| Key / file | Purpose |
|---|---|
| `.pre-commit-config.yaml` | Hook versions and blocking severity levels |
| `.semgrep/ai-gen-rules.yml` | Custom rules for AI-generated patterns |
| `.cursorrules` | Developer-facing contract enforced by the IDE-side agent |
| `.github/workflows/secure-ai-gen.yml` | 4-job CI fan-out (semgrep / bearer / trivy / gitleaks) |
| `scripts/forbidden_patterns.sh` | Cheap `grep` safety net for `except: pass`, debug prints |

### Secrets (GitHub Actions)

| Secret | Required for |
|---|---|
| `LITELLM_MASTER_KEY` | Any DSPy / Promptfoo step routed via LiteLLM |
| `SONAR_TOKEN` | Optional SonarQube step |
| `SONAR_HOST_URL` | Optional SonarQube step |

---

## Extending with DSPy + Promptfoo

- **DSPy** — author a test-generation step that takes a diff + the functions added and emits pytest / Go tests that exercise the contract from `.cursorrules` rule 6 (coverage ≥ 70%). Route LLM calls via `LITELLM_MASTER_KEY`.
- **Promptfoo** — pin a `promptfoo.yml` with prompt-injection, PII-leak, and tool-misuse test cases; run it as an extra CI job that fails the build on regression.

Both steps are intentionally not pre-wired — their policy depends on the project. This template ships the scanner spine; you add the evaluator heads.

---

## Best practices

- **Pin every hook version.** Unpinned scanners silently upgrade and can break the build.
- **Block only on severity ≥ HIGH.** Lower severities as PR comments, not blockers.
- **Keep `ai-gen-rules.yml` in the repo, not centralized.** Project-specific rules belong next to the code.
- **Run Semgrep `--skip-unknown-extensions`** to avoid noise on lock files and binaries.
- **Gitleaks with `fetch-depth: 0`** to catch secrets in the full history, not just the PR.

## Roadmap

- [ ] Ship a reference DSPy test-gen module and Promptfoo config.
- [ ] Add SonarQube job as opt-in matrix entry.
- [ ] Policy packs per ecosystem (Go-only, Python-only, TS-only).
- [ ] Pre-commit hook that verifies every `@tool` carries `operation_id` via AST (not pattern).
- [ ] "Fix-it" PR suggestions via Claude Code from Semgrep findings.

## License

Apache 2.0 — see [LICENSE](LICENSE).
