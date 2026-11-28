# Security controls

This document maps every control in this repository to the risk it addresses in the **OWASP Top 10 CI/CD Security Risks** (CICD-SEC-1 to 10), names the real incidents that motivate it, and lists what the design still does not cover.

## Threat model in one paragraph

Assume an attacker can open pull requests (including from forks), can publish or hijack an upstream dependency or GitHub Action, and may at some point steal a developer credential. The pipeline must ensure that (1) untrusted code never runs where secrets or write access exist, (2) nothing it consumes can change underneath it without review, (3) a stolen credential has as little reach and lifetime as possible, and (4) the cluster refuses to run anything this pipeline did not build, scan and sign, even if Git itself is subverted.

## Trust zones

| Zone | Where | Runs untrusted code? | Credentials available |
|---|---|---|---|
| 1. PR checks | `pr-checks.yml` on `pull_request` | Yes | Read-only `GITHUB_TOKEN`, no secrets |
| 2. Release | `release.yml` on `main`, gated by `production` environment approval | No (reviewed code only) | Job-scoped token (`packages:write`), OIDC for signing, nothing long-lived |
| 3. Deploy | Argo CD + Kyverno in the cluster | No | None held by CI (pull model) |

## Control → risk mapping

| # | Control | Where | OWASP risk(s) | Incident it answers |
|---|---|---|---|---|
| 1 | `pull_request` (never `pull_request_target`); no `secrets.*` in Zone 1 | `pr-checks.yml` | SEC-4 Poisoned Pipeline Execution | Pwn-request class; Ultralytics (2024) |
| 2 | `permissions: {}` at workflow level; each job requests the minimum | both workflows | SEC-5 Insufficient PBAC | tj-actions (2025): leaked tokens' power = their permissions |
| 3 | `persist-credentials: false` on every checkout | both workflows | SEC-6 Credential Hygiene | Token theft from `.git/config` |
| 4 | No `${{ }}` inside `run:`; untrusted values bound via `env:` | both workflows | SEC-4 PPE | Expression-injection class; Ultralytics (branch-name injection) |
| 5 | Protected `main` (PR required, required status checks, no force-push) + CODEOWNERS on workflows, deploy, scanner configs | repo settings, `CODEOWNERS` | SEC-1 Flow Control | Direct-PPE and "edit the gate config" bypasses (CI/CD Goat: Dodo) |
| 6 | `production` environment with required reviewer before any release | `release.yml`, settings | SEC-1 Flow Control | A merged-but-malicious change still needs a human to release |
| 7 | All actions pinned to full commit SHA (+ version comment) | both workflows | SEC-3 Dependency Chain Abuse, SEC-8 3rd-party services | tj-actions/changed-files (2025); trivy-action retagging (Mar 2026) |
| 8 | trivy-action pinned to the advisory-verified safe commit; Trivy binary pinned to v0.69.3 | both workflows | SEC-3, SEC-8 | GHSA-69fq-xp46-6x23 (TeamPCP, Mar 2026) |
| 9 | Scanner containers and base image pinned by digest | `pr-checks.yml`, `Dockerfile` | SEC-3 | Mutable tags inside "pinned" actions (unpinnable-actions research) |
| 10 | Python deps hash-locked; `pip install --require-hashes --no-deps` | `requirements*.txt`, `Dockerfile`, CI | SEC-3 | Dependency confusion (PyTorch/torchtriton, 2022); poisoned releases |
| 11 | Dependabot for actions, pip, docker, with 7-day **cooldown** | `dependabot.yml` | SEC-3, SEC-7 | Shai-Hulud (2025), tj-actions: malicious versions were pulled within hours or days |
| 12 | Secret scan of full Git history (gitleaks) + GitHub push protection | Zone 1, settings | SEC-6 | Leaked keys in history; history-rewrite isn't remediation |
| 13 | SAST (Semgrep: Python, Dockerfile, GitHub Actions rulesets) | Zone 1 | SEC-4, SEC-7 | Insecure code and workflow patterns |
| 14 | IaC/config scan (Checkov: Dockerfile, Kubernetes, GitHub Actions), hard-fail | Zone 1 | SEC-7 Insecure System Configuration | Misconfigured manifests and images |
| 15 | Workflow audit (zizmor) of this repo's own workflows | Zone 1 | SEC-4, SEC-5 | Dangerous triggers, template injection, excessive permissions, unpinned uses |
| 16 | Image CVE gate (Trivy, fixable CRITICAL/HIGH) in PR **and** on the pushed release digest | both workflows | SEC-3 | Known-vulnerable components shipping |
| 17 | Harden-Runner on every job (audit → block egress allowlist) | both workflows | SEC-10 Logging/Visibility, SEC-6 | Codecov (2021), tj-actions: exfiltration needs an outbound path |
| 18 | Privileged job never restores a cache (`cache: false`) | `release.yml` | SEC-4 | Ultralytics cache poisoning (2024) |
| 19 | Registry login with the short-lived job token; no stored credentials | `release.yml` | SEC-6, SEC-2 IAM | CircleCI (2023), Codecov: long-lived secrets are the prize |
| 20 | Keyless signing by digest (cosign → Fulcio → Rekor) | `release.yml` | SEC-9 Artifact Integrity | SolarWinds/3CX: unsigned or unverifiable artifacts |
| 21 | Scan **before** sign: signature = "passed every gate" seal | `release.yml` | SEC-9, SEC-1 | A vulnerable image can exist in the registry but can never deploy |
| 22 | SLSA build provenance + SBOM attestations (Sigstore, stored in registry) | `release.yml` | SEC-9, SEC-3 | "Which builds contain X?" (Log4Shell, xz-utils response) |
| 23 | Promotion only after `cosign verify` (signature) + `cosign verify-attestation` (SLSA provenance, SBOM), each pinned to the exact workflow identity and issuer | `scripts/` | SEC-9, SEC-1 | "Signed by anyone" is worthless; identity pinning is the control |
| 24 | Pull-based GitOps (Argo CD); CI holds no cluster credentials | `deploy/argocd/` | SEC-2, SEC-6 | Pipeline-to-cluster pivots (CI/CDon't) |
| 25 | AppProject fence: one repo, one namespace, no cluster-scoped kinds, kind allowlist | `deploy/argocd/appproject.yaml` | SEC-5, SEC-7 | App repo granting itself cluster-admin; Argo CD tenant escapes |
| 26 | Kyverno: signature from `release.yml@refs/heads/main` **and** registry/digest allowlist | `deploy/cluster/` | SEC-9, SEC-1 | Even a malicious commit that passes Git cannot run an unsigned image |
| 27 | Pod Security "restricted", non-root UID 10001, read-only root FS, drop ALL caps, seccomp, no SA token | `deploy/`, `Dockerfile` | SEC-7 | Container breakout and lateral movement |
| 28 | Default-deny NetworkPolicy, no egress | `deploy/manifests/networkpolicy.yaml` | SEC-7, SEC-10 | Runtime exfiltration from a compromised pod |
| 29 | Minimal image: allowlist `.dockerignore`, runtime deps only, gunicorn (not dev server) | `Dockerfile` | SEC-6, SEC-7 | Secrets or `.git` baked into image layers |

## Coverage by OWASP risk

| OWASP CI/CD risk | Controls |
|---|---|
| CICD-SEC-1 Insufficient Flow Control Mechanisms | 5, 6, 21, 23, 26 |
| CICD-SEC-2 Inadequate Identity and Access Management | 19, 24 (plus repo settings: least-privilege collaborators) |
| CICD-SEC-3 Dependency Chain Abuse | 7, 8, 9, 10, 11, 16, 22 |
| CICD-SEC-4 Poisoned Pipeline Execution | 1, 4, 13, 15, 18 |
| CICD-SEC-5 Insufficient PBAC | 2, 15, 25 |
| CICD-SEC-6 Insufficient Credential Hygiene | 3, 12, 17, 19, 24, 29 |
| CICD-SEC-7 Insecure System Configuration | 11, 13, 14, 25, 27, 28, 29 |
| CICD-SEC-8 Ungoverned Usage of 3rd Party Services | 7, 8 |
| CICD-SEC-9 Improper Artifact Integrity Validation | 20, 21, 22, 23, 26 |
| CICD-SEC-10 Insufficient Logging and Visibility | 17, 28 (plus GitHub audit log; see residual risks) |

## Local validation (before first push)

Every Zone 1 gate was run locally with the same pinned images:

| Gate | Result |
|---|---|
| Unit tests (hash-locked install) | 3 passed |
| gitleaks | no leaks |
| Semgrep (python, dockerfile, github-actions) | 0 findings |
| Checkov (dockerfile, kubernetes, github_actions) | 269 passed, 0 failed |
| zizmor (offline) | no findings |
| Trivy (fixable CRITICAL/HIGH) | **First run failed the gate** on a real finding: `libzstd1` CVE-2026-124851 (HIGH) in the digest-pinned Debian base. Debian had the fix but `python:3.12-slim` hadn't been rebuilt yet. Fixed by applying Debian security updates in the Dockerfile (not by ignoring it). Re-run: 0 fixable CRITICAL/HIGH. |
| Smoke test (read-only FS, `--cap-drop ALL`, no-new-privileges) | `/health` OK, runs as uid 10001, writes to `/app` rejected |

## Residual risks and known limitations

Honest gaps. A control set that claims none isn't being honest.

1. **Signing proves origin, not safety.** A malicious change that gets through review into `main` and past the release approval will be built, signed and attested legitimately (the xz-utils lesson). Review quality and the `production` approval are the controls here; signatures can't help.
2. **Scanner images aren't tracked by Dependabot.** They're digest-pinned inside `run:` steps, so they're safe from retagging but go stale unless bumped manually.
3. **Harden-Runner starts in audit mode.** Egress is monitored, not blocked, until each job's allowlist is reviewed and enforced. Its free tier also requires a public repository.
4. **Solo maintainer.** Branch protection can't require a second reviewer when there's only one person, so flow control rests on required status checks plus the environment approval.
5. **Promotion is manual.** A human runs `promote.sh`. That's deliberate: no cross-repo token or write-capable bot exists to be stolen. Automating it would need a GitHub App with narrowly scoped permissions.
6. **Kyverno verifies the signature, not the attestations.** Provenance and SBOM are verified at promotion time (`verify-release.sh`), not at admission. Kyverno's newer `ImageValidatingPolicy` can enforce attestations in-cluster as a next step.
7. **Logging.** GitHub's audit log and Harden-Runner insights exist but aren't streamed to a SIEM here. A production setup would stream both for retention and correlation (e.g. with cloud audit logs if OIDC is used for deployment).
8. **Scanner configs live in the repo they scan.** `.gitleaks.toml` and `.trivyignore` could be weakened by a PR. CODEOWNERS review is the mitigation; a stricter setup keeps gate configuration outside the scanned repo.
