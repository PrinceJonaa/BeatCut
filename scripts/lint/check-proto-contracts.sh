#!/bin/bash
# scripts/lint/check-proto-contracts.sh
# Verifies that all required protobuf contracts exist

set -euo pipefail

VIOLATIONS=0

echo "Checking protobuf contracts..."

REQUIRED_PROTOS=(
  "contracts/proto/beatmap.proto"
  "contracts/proto/clip.proto"
  "contracts/proto/cut.proto"
  "contracts/proto/edit_graph.proto"
  "contracts/proto/gradient_upload.proto"
  "contracts/proto/model_update.proto"
)

for PROTO in "${REQUIRED_PROTOS[@]}"; do
  if [ -f "$PROTO" ]; then
    echo "  ✓ $PROTO exists"
  else
    echo "  ✗ MISSING: $PROTO"
    VIOLATIONS=$((VIOLATIONS + 1))
  fi
done

echo ""
if [ $VIOLATIONS -eq 0 ]; then
  echo "✓ Proto contract check PASSED — all contracts present"
  exit 0
else
  echo "✗ Proto contract check FAILED — $VIOLATIONS contract(s) missing"
  exit 1
fi
