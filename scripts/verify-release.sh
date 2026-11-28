#!/usr/bin/env bash
# Verify a released image BEFORE trusting it: the same identity check the cluster's
# Kyverno policy performs, plus the SLSA provenance and SBOM attestations.
#
# Usage:   scripts/verify-release.sh sha256:<64-hex-digest>
#          (use the digest on the "Image:" line of the Release run summary)
# Needs:   cosign on PATH, OR Docker (falls back to cosign's official container,
#          pinned by digest). No GitHub login required: everything is verified
#          from the public registry and the Sigstore transparency log.
set -euo pipefail

OWNER_REPO="ethbhuvesh/secure-pipeline-ref"
IMAGE="ghcr.io/${OWNER_REPO}"
IDENTITY="https://github.com/${OWNER_REPO}/.github/workflows/release.yml@refs/heads/main"
ISSUER="https://token.actions.githubusercontent.com"
# cosign v3.1.5, pinned by digest (used only when cosign isn't installed locally).
COSIGN_IMAGE="ghcr.io/sigstore/cosign/cosign@sha256:191099139868a6cd02abae63f2919e0915dcaa7bcc22bda6fbd11fd0dd5599e7"

digest="${1:?usage: scripts/verify-release.sh sha256:<digest>}"
if [[ ! "$digest" =~ ^sha256:[a-f0-9]{64}$ ]]; then
  echo "error: '$digest' is not a sha256 digest" >&2
  exit 1
fi
ref="${IMAGE}@${digest}"

if command -v cosign >/dev/null 2>&1; then
  cosign() { command cosign "$@"; }
elif command -v docker >/dev/null 2>&1; then
  cosign() { docker run --rm "$COSIGN_IMAGE" "$@"; }
else
  echo "error: need cosign or docker on PATH" >&2
  exit 1
fi

# Every check pins BOTH the signer identity (this repo's release workflow on main)
# and the OIDC issuer. "Signed by anyone" proves nothing: anyone with a GitHub
# account can obtain a Fulcio certificate.
check() {
  local label=$1; shift
  echo "==> ${label}"
  if ! cosign "$@" "$ref" \
      --certificate-identity "$IDENTITY" \
      --certificate-oidc-issuer "$ISSUER" >/dev/null 2>"${TMPDIR:-/tmp}/verify-release.err"; then
    echo "FAILED: ${label}" >&2
    tail -n 5 "${TMPDIR:-/tmp}/verify-release.err" >&2
    exit 1
  fi
}

check "1/3 Signature: signed by release.yml on main, logged in Rekor" \
  verify
check "2/3 SLSA build provenance: built by that workflow from this repo" \
  verify-attestation --type "https://slsa.dev/provenance/v1"
check "3/3 SBOM attestation: present and signed by the same workflow" \
  verify-attestation --type "https://spdx.dev/Document/v2.3"

echo "OK: ${ref} is verified."
