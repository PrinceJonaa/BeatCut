#!/bin/bash
# scripts/verify/verify-WF-006.sh
# Verifies WF-006: Federated Sync

set -euo pipefail

PASS=0
FAIL=0

echo "Verifying WF-006: Federated Sync"
echo "================================="

for FILE in FederatedTrainer.swift DifferentialPrivacy.swift GradientUploader.swift; do
  echo "  Checking ARTCUT/Federated/$FILE..."
  if [ -f "ARTCUT/Federated/$FILE" ]; then
    echo "  ✓ PASS"; PASS=$((PASS+1))
  else
    echo "  ✗ FAIL"; FAIL=$((FAIL+1))
  fi
done

# Privacy invariant check
echo "  Checking privacy invariants in GradientUploader..."
if [ -f "ARTCUT/Federated/GradientUploader.swift" ]; then
  if grep -v '^\s*//' "ARTCUT/Federated/GradientUploader.swift" | grep -q "artist_id\|user_id\|device_id"; then
    echo "  ✗ PRIVACY VIOLATION: PII field found in GradientUploader"
    FAIL=$((FAIL+1))
  else
    echo "  ✓ PASS: No PII fields"; PASS=$((PASS+1))
  fi
fi

echo ""
echo "══════════════════════════════════════════════"
echo "  RESULT: $PASS PASS / $FAIL FAIL"
echo "══════════════════════════════════════════════"

if [ $FAIL -eq 0 ]; then
  echo "  → Ready to run: ./scripts/log/log-task-verified.sh WF-006 'script::verify-WF-006.sh' 'PASS'"
  exit 0
else
  echo "  → Task NOT verified. Fix failures before logging."
  exit 1
fi
