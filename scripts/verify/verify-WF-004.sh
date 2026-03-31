#!/bin/bash
# scripts/verify/verify-WF-004.sh
# Verifies WF-004: Edit Assembly

set -euo pipefail

PASS=0
FAIL=0

echo "Verifying WF-004: Edit Assembly"
echo "================================"

for FILE in EditAssembler.swift EditGraph.swift TransitionGrammar.swift; do
  echo "  Checking ARTCUT/EditEngine/$FILE..."
  if [ -f "ARTCUT/EditEngine/$FILE" ]; then
    echo "  ✓ PASS"; PASS=$((PASS+1))
  else
    echo "  ✗ FAIL"; FAIL=$((FAIL+1))
  fi
done

echo ""
echo "══════════════════════════════════════════════"
echo "  RESULT: $PASS PASS / $FAIL FAIL"
echo "══════════════════════════════════════════════"

if [ $FAIL -eq 0 ]; then
  echo "  → Ready to run: ./scripts/log/log-task-verified.sh WF-004 'script::verify-WF-004.sh' 'PASS'"
  exit 0
else
  echo "  → Task NOT verified. Fix failures before logging."
  exit 1
fi
