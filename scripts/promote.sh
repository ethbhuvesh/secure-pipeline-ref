#!/usr/bin/env bash
# Promote a released image into the GitOps manifests. Promotion is gated on verification:
# a digest that fails the signature/provenance/SBOM checks is never written to Git.
#
# Usage:   scripts/promote.sh sha256:<64-hex-digest>
# Then:    open a PR with the change. Argo CD deploys it after merge.
set -euo pipefail
cd "$(dirname "$0")/.."

digest="${1:?usage: scripts/promote.sh sha256:<digest>}"
manifest="deploy/manifests/deployment.yaml"
image="ghcr.io/ethbhuvesh/secure-pipeline-ref"

scripts/verify-release.sh "$digest"

sed -i -E "s#(${image})@sha256:[a-f0-9]{64}#\1@${digest}#" "$manifest"

if ! grep -q "${image}@${digest}" "$manifest"; then
  echo "error: digest was not written to ${manifest}" >&2
  exit 1
fi

short="${digest#sha256:}"
short="${short:0:12}"
cat <<EOF

Promoted ${image}@${digest} in ${manifest}.

Next, open a PR:
  git checkout -b promote-${short}
  git add ${manifest}
  git commit -m "Promote ${short}"
  git push -u origin promote-${short}
EOF
