#!/bin/bash
# scripts/lint/check-privacy-invariants.sh
# Enforces Privacy Invariant Law: No PII fields in gradient upload types

set -euo pipefail

VIOLATIONS=0
PII_FIELDS=("artist_id" "user_id" "device_id")

echo "Checking privacy invariants..."

# Check protobuf contracts
GRADIENT_PROTO="contracts/proto/gradient_upload.proto"
if [ -f "$GRADIENT_PROTO" ]; then
  for FIELD in "${PII_FIELDS[@]}"; do
    # Skip comments (lines starting with //)
    if grep -v '^\s*//' "$GRADIENT_PROTO" | grep -q "$FIELD"; then
      echo "  ✗ VIOLATION: $GRADIENT_PROTO contains PII field '$FIELD' outside comments"
      VIOLATIONS=$((VIOLATIONS + 1))
    fi
  done
fi

# Check Swift source files for GradientUpload-related types
if [ -d "ARTCUT/Federated" ]; then
  while IFS= read -r -d '' file; do
    for FIELD in "${PII_FIELDS[@]}"; do
      if grep -v '^\s*//' "$file" | grep -q "$FIELD"; then
        echo "  ✗ VIOLATION: $file contains PII field '$FIELD'"
        VIOLATIONS=$((VIOLATIONS + 1))
      fi
    done
  done < <(find "ARTCUT/Federated" -name "*.swift" -print0)
fi

# Check Rust server source
if [ -d "Server/src" ]; then
  while IFS= read -r -d '' file; do
    for FIELD in "${PII_FIELDS[@]}"; do
      if grep -v '^\s*//' "$file" | grep -q "$FIELD"; then
        echo "  ✗ VIOLATION: $file contains PII field '$FIELD'"
        VIOLATIONS=$((VIOLATIONS + 1))
      fi
    done
  done < <(find "Server/src" -name "*.rs" -print0)
fi

echo ""
if [ $VIOLATIONS -eq 0 ]; then
  echo "✓ Privacy invariant check PASSED — no PII fields in gradient upload types"
  exit 0
else
  echo "✗ Privacy invariant check FAILED — $VIOLATIONS violation(s) found"
  echo "  GradientUploadRequest must NEVER contain artist_id, user_id, or device_id"
  exit 1
fi
