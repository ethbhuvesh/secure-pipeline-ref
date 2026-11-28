#!/usr/bin/env bash
# Verify a released image BEFORE trusting it: the same identity checks the cluster's
# Kyverno policy performs, plus the provenance and SBOM attestations.
#
# Usage:   scripts/verify-release.sh sha256:<64-hex-digest>
# Needs:   cosign, gh (logged in: `gh auth login`)
set -euo pipefail

OWNER_REPO="ethbhuvesh/secure-pipeline-ref"
IMAGE="ghcr.io/${OWNER_REPO}"
WORKFLOW="${OWNER_REPO}/.github/workflows/release.yml"
IDENTITY="https://github.com/${WORKFLOW}@refs/heads/main"
ISSUER="https://token.actions.githubusercontent.com"

digest="${1:?usage: scripts/verify-release.sh sha256:<digest>}"
if [[ ! "$digest" =~ ^sha256:[a-f0-9]{64}$ ]]; then
  echo "error: '$digest' is not a sha256 digest" >&2
  exit 1
fi
ref="${IMAGE}@${digest}"

echo "==> 1/3 Signature: signed by ${WORKFLOW} on main, logged in Rekor"
cosign verify "$ref" \
  --certificate-identity "$IDENTITY" \
  --certificate-oidc-issuer "$ISSUER" >/dev/null

echo "==> 2/3 SLSA build provenance: built by that workflow from this repo"
gh attestation verify "oci://${ref}" \
  --repo "$OWNER_REPO" \
  --signer-workflow "$WORKFLOW" >/dev/null

echo "==> 3/3 SBOM attestation present and signed by the same workflow"
gh attestation verify "oci://${ref}" \
  --repo "$OWNER_REPO" \
  --signer-workflow "$WORKFLOW" \
  --predicate-type "https://spdx.dev/Document/v2.3" >/dev/null

echo "OK: ${ref} is verified."
