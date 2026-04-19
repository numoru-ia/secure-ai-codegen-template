> Read the full article on Numoru: https://numoru.com/en/contributions/vibe-coding-seguro-pipeline-qa

# secure-ai-codegen-template

Pre-commit + CI pipeline template that keeps "vibe coding" safe: Semgrep + Bearer + Trivy + SonarQube + Gitleaks + DSPy test generation + Promptfoo.

Companion to: [Vibe coding seguro: pipeline de QA](https://numoru.com/contribuciones/vibe-coding-seguro-pipeline-qa).

## Fork & use

```bash
git clone https://github.com/numoru-ia/secure-ai-codegen-template.git
cd secure-ai-codegen-template
cp .cursorrules ~/project/
cp -r .semgrep ~/project/
cp .pre-commit-config.yaml ~/project/
cp -r .github ~/project/
```

Set GitHub secrets: `LITELLM_MASTER_KEY`, `SONAR_TOKEN`, `SONAR_HOST_URL`.

## Rules enforced

- Hardcoded API keys → ERROR
- LLM calls without timeout → WARNING
- Prompt injection via user input concat → ERROR
- SQL string concatenation → ERROR
- Agent tools without `operation_id` → WARNING
- OWASP top ten (`p/owasp-top-ten`) → ERROR
