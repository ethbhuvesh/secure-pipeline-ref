# secure-pipeline-ref

A reference CI/CD pipeline for a small containerised Flask service, built so that **every stage has a security control and every control maps to a named risk** (OWASP Top 10 CI/CD Security Risks). The app is deliberately trivial. The pipeline is the point.

What it demonstrates:

- **Untrusted code never shares a job with secrets or write access.** PR checks run with a read-only token and no secrets. Only reviewed code on `main` can build a release.
- **No long-lived credentials anywhere.** Registry auth uses the job's short-lived token. Signing is keyless (OIDC → Fulcio → Rekor). There are no cloud keys or signing keys to steal.
- **Everything is pinned.** Actions by commit SHA, the base image and scanner images by digest, Python dependencies by hash. Dependabot bumps them with a 7-day cooldown.
- **Six automated gates:** tests, secrets (gitleaks), SAST (Semgrep), IaC/config (Checkov), workflow audit (zizmor), image CVEs (Trivy).
- **Verifiable artifacts:** signed image, SLSA build provenance, SBOM attestation.
- **The cluster enforces it.** Argo CD (pull-based GitOps, fenced by an AppProject) plus a Kyverno policy that only admits images signed by this repo's release workflow.

See [SECURITY-CONTROLS.md](SECURITY-CONTROLS.md) for the control-by-control mapping to OWASP CI/CD risks, the real incidents each control answers, and the residual risks.

**Study guide:** the [secure-pipeline-ref Field Guide](https://ethbhuvesh.github.io/secure-pipeline-ref/) ([`docs/index.html`](docs/index.html)) walks through the whole pipeline visually: the three trust zones, the 18-step life of one change, how keyless signing and the Kyverno gate work, and what happened during the first real release.

## How this project was made

This repository was **generated with the help of AI** (Claude) as the capstone of a self-directed, 45-day CI/CD security study plan. The files were written with AI assistance and validated locally before publishing; the design decisions and their rationale are documented in [SECURITY-CONTROLS.md](SECURITY-CONTROLS.md).

The **concepts behind it were not learned through this repo**. I covered them individually beforehand, through theory and separate hands-on labs in my own private repositories and local environments (WSL, Docker, kind). Every lab followed the same loop: build the vulnerable setup, demonstrate the issue, fix it, and write up the attack, root cause, OWASP CI/CD risk and remediation.

**Hands-on labs**

| Area | What I did |
|---|---|
| Pipeline fundamentals | Built a CI pipeline from scratch (tests, Docker build, secrets, artifacts between jobs, manual triggers) and its Jenkins and GitLab CI equivalents |
| Container build security | Recovered a secret from Docker image layers, compared `ARG` vs build secrets, ran as non-root, showed why Docker-group/socket access equals root |
| Threat modelling | Threat-modelled my own pipeline: trust diagram, attack paths mapped to the OWASP Top 10 CI/CD Security Risks, defender checklist |
| CI/CD Goat (all 11 challenges) | Direct, indirect and public poisoned pipeline execution; dependency-chain abuse; IaC scanner bypass; Jenkins IAM weaknesses; Codecov-style script tampering; flow-control bypass; package-registry abuse. Written up per challenge |
| GitHub Actions | Built four intentionally vulnerable workflows in a private repo and fixed each: `pull_request_target` "pwn request", expression injection, `workflow_run` artifact poisoning, `GITHUB_TOKEN` exposure via persisted credentials. Then compared zizmor, actionlint, octoscan and poutine on the vulnerable vs fixed versions |
| Secrets | Tested log-masking behaviour and its limits, scanned Git history with gitleaks and trufflehog, assessed secret exposure with nord-stream, practised rotation as the real remediation |
| Self-hosted runners | Registered a runner, showed files persisting between jobs, then rebuilt it as ephemeral and confirmed the persistence was gone |
| Actions supply chain | SHA pinning with Dependabot, and auditing third-party actions for unpinnable patterns (mutable images, unpinned installs, `curl \| sh`) |
| OIDC and cloud identity | Workload identity federation and trust-policy conditions (`aud`, `sub`), comparing broken, branch-scoped and environment-scoped policies |
| Runtime defence | Harden-Runner egress monitoring and blocking, and the GitHub Actions Goat defence lessons (egress filtering, file-tampering detection, forensics, secret rotation, action review) |
| Pipeline-to-cloud pivots | The CI/CDon't chain: Docker-socket container escape, metadata-service credential exposure, and the controls for each hop |
| Artifact integrity | SBOM generation and scanning, keyless signing with cosign and Rekor, SLSA build provenance, and verifying all three |
| Scanners as gates | Secrets, SAST, dependency/image and IaC scanners wired as blocking gates, with a block-vs-warn policy and tuning |
| GitOps and admission control | Argo CD with AppProject/RBAC boundaries, and Kyverno policies admitting only signed images |
| Detection and response | Tracing pipeline activity in GitHub audit logs, writing detection rules, and incident-response steps for a CI compromise |
| AI/ML pipeline security | Model-file risks (pickle vs safetensors, model scanning), prompt injection against CI agents, model signing and provenance |

**Theory**

Alongside the labs, I studied the frameworks, platform internals and design trade-offs behind each control:

| Area | Concepts |
|---|---|
| Frameworks and standards | OWASP Top 10 CI/CD Security Risks, the CI/CD Threat Matrix, CISA/NSA *Defending CI/CD Environments*, NIST SSDF (SP 800-218), US Executive Order 14028, SLSA build levels L0–L3 |
| Source-control governance | Branch protection vs rulesets, CODEOWNERS for pipeline files, signed commits and tags (GPG, SSH, gitsign) and what "Verified" does and doesn't prove, tag protection, token types (classic vs fine-grained PATs, GitHub App tokens, deploy keys, `GITHUB_TOKEN`), bot self-approval |
| CI platform security models | Jenkins (controller vs agents, script console, Groovy sandbox, credentials store, plugin risk), GitLab (protected branches and variables, `CI_JOB_TOKEN` scope, runner registration, Docker-in-Docker privilege), Azure DevOps service connections, CircleCI/Travis/Bitbucket secret models |
| GitHub Actions internals | Trust level of each trigger, the two-pass template engine behind expression injection, `GITHUB_ENV`/`GITHUB_OUTPUT` injection, reusable workflows and `secrets: inherit`, environments and deployment protection, fork-PR approval settings, label-gating TOCTOU, cache scoping and poisoning |
| Runner infrastructure | Runner identity and credential files, runner hijacking, Actions Runner Controller and runner groups, network segmentation, IMDSv1 vs IMDSv2 and hop limits, multi-tenant runners, CI resource abuse |
| Secrets management | How log masking works and why it isn't access control, why history rewriting isn't remediation, dynamic and short-lived secrets (Vault, cloud secret managers), push protection, registry tokens in `.npmrc`/`.pypirc` |
| Dependency supply chain | Dependency confusion, typosquatting and starjacking, lockfiles and hash pinning, install-time scripts, repojacking, trusted publishing (PyPI, npm provenance), base-image trust, release cooldowns |
| OIDC and workload identity | The token exchange flow, `iss`/`aud`/`sub` claims and how `sub` changes per trigger, `StringEquals` vs `StringLike`, the `aud`-only misconfiguration, immutable subject claims, GCP and Azure workload identity federation |
| Artifact integrity | SBOM formats (SPDX, CycloneDX) and generate-vs-scan, Sigstore's trust model (Fulcio short-lived certificates, Rekor transparency log, why a discarded key still verifies), in-toto attestations, what SBOM, signature and provenance each prove, and what none of them prove |
| Runtime defence and detection | Static analysis vs runtime monitoring and where each stops, eBPF-based enforcement, control-plane vs runtime logs, audit-log retention and SIEM streaming, detection-rule design, incident response for a CI compromise |
| GitOps and admission control | Push vs pull CD, Argo CD's architecture and attack surface, AppProject and RBAC multi-tenancy, Kyverno vs OPA Gatekeeper vs Sigstore policy-controller, fail-open vs fail-closed webhooks |
| AI/ML pipelines | Why pickle deserialisation executes code and how safetensors avoids it, model-scanner limits, prompt injection as untrusted input to CI agents (the "lethal trifecta"), ML-BOM/AI-BOM, OpenSSF model signing, dataset provenance and data poisoning |

I also studied real incidents and mapped each to the control that would have stopped it: SolarWinds, Codecov, CircleCI, 3CX, PyTorch/torchtriton, xz-utils, Ultralytics, tj-actions/changed-files, Shai-Hulud, the Argo CD path-traversal CVE and the 2026 trivy-action compromise.

This repository brings those separately studied and practised pieces together into one pipeline.

## Architecture

```mermaid
flowchart LR
  subgraph Z1["Zone 1 · untrusted (pull_request)"]
    PR[Pull request] --> C1[tests] & C2[gitleaks] & C3[Semgrep] & C4[Checkov] & C5[zizmor] & C6[Trivy]
  end
  subgraph Z2["Zone 2 · trusted (main + approval)"]
    M[merge to main] --> A{production\nenvironment\napproval}
    A --> B[build + push\nby digest] --> S[SBOM] --> T[Trivy gate] --> G[cosign keyless sign] --> P[provenance +\nSBOM attestations]
  end
  subgraph Z3["Zone 3 · deploy (no CI credentials)"]
    V[scripts/promote.sh\nverify, then edit digest] --> PR2[PR to deploy/manifests] --> AR[Argo CD pulls] --> K{Kyverno:\nsigned by release.yml?}
    K -- yes --> RUN[Pod runs]
    K -- no --> DENY[Denied]
  end
  C1 & C2 & C3 & C4 & C5 & C6 --> M
  P --> V
```

## Repository layout

```
.github/
  workflows/pr-checks.yml     Zone 1: six gates, read-only, no secrets
  workflows/release.yml       Zone 2: build → SBOM → scan → sign → attest
  dependabot.yml              pin maintenance with cooldown
  CODEOWNERS                  review required for security-sensitive paths
deploy/
  manifests/                  what Argo CD syncs (Deployment pinned by digest)
  argocd/                     AppProject fence + Application (admin-applied once)
  cluster/                    namespace (Pod Security "restricted") + Kyverno policy
scripts/
  verify-release.sh           cosign checks (signature, provenance, SBOM) for a digest
  promote.sh                  verify, then write the digest into the manifests
docs/index.html               visual study guide, served with GitHub Pages
Dockerfile                    digest-pinned base, hash-locked deps, non-root
requirements*.in / *.txt      dependency intent / hash-locked lockfiles
```

## One-time GitHub setup

Create the repository **public** at `github.com/ethbhuvesh/secure-pipeline-ref`. Public is required for Harden-Runner's free tier and lets the cluster pull the image without credentials. Nothing secret lives in this repo.

Then push (from WSL, in this folder):

```bash
git remote add origin git@github.com:ethbhuvesh/secure-pipeline-ref.git
git push -u origin main
```

Then, in the repository settings:

1. **Actions → General**
   - Workflow permissions: **Read repository contents** (read-only default token).
   - Leave **"Allow GitHub Actions to create and approve pull requests"** unchecked.
   - Fork pull request workflows: **Require approval for all outside collaborators**.
2. **Environments → New environment `production`**
   - Add yourself as a **required reviewer**.
   - Deployment branches: **Selected branches → `main`**.
3. **Rules → Rulesets → New branch ruleset** (target: default branch)
   - Require a pull request before merging. Solo maintainer: set required approvals to 0, because you can't approve your own PR. With collaborators: 1+ and "Require review from Code Owners".
   - Require status checks to pass: add all six **PR checks** jobs once they've run once.
   - Block force pushes. Restrict deletions.
4. **Security → Code security**: enable **Secret scanning** and **Push protection**, and Dependabot alerts.
5. **Packages**: after the first release, open the `secure-pipeline-ref` package → Package settings → visibility **Public**.

## Releasing and deploying

1. Merge a PR to `main`. `release.yml` waits for your approval on the `production` environment, then builds, scans, signs and attests. The run summary prints the digest.
2. Promote it, using the digest on the **`Image:`** line of the run summary (needs `cosign`, or just Docker; no GitHub login):
   ```bash
   scripts/promote.sh sha256:<digest-from-run-summary>
   ```
   This refuses to continue unless the signature, provenance and SBOM all verify. Then open the PR it suggests and merge it.
3. Argo CD syncs `deploy/manifests` and Kyverno admits the pod only if it's signed by `release.yml` on `main`.

### Local cluster (kind + Argo CD + Kyverno)

```bash
kind create cluster --name secure-ref
kubectl create namespace argocd
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
helm repo add kyverno https://kyverno.github.io/kyverno/ && helm repo update
helm install kyverno kyverno/kyverno -n kyverno --create-namespace
kubectl apply -f deploy/cluster/            # namespace + Kyverno policy (admin)
kubectl apply -f deploy/argocd/             # AppProject + Application (admin)
```

Prove the gate: `kubectl run test -n secure-app --image=nginx` is denied, and so is an unsigned image from your own registry.

## Harden-Runner: audit first, then block

All jobs start in `egress-policy: audit`. After the first green run, open the Harden-Runner insights link in each job's log, review the endpoints it contacted, and switch that job to:

```yaml
with:
  egress-policy: block
  allowed-endpoints: >
    <the endpoints from the insights page>
```

Starting with block on an untuned allowlist just breaks the build. This is the same audit → tune → enforce lifecycle used for every gate here.

## Maintenance

- Dependabot opens grouped PRs for actions, pip and the base image digest, with a 7-day cooldown. Review them like code.
- The scanner images in `pr-checks.yml` (`*_IMAGE`) are pinned by digest inside `run:` steps, which Dependabot doesn't track. Bump them deliberately: pull the new tag, take its digest, and update the comment.
- Regenerate lockfiles after editing `requirements*.in`:
  `pip-compile --generate-hashes --allow-unsafe requirements.in` (and the same for `requirements-dev.in`).
