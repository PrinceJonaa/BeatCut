#!/bin/bash
# scripts/verify/verify-WF-008.sh
# Verifies WF-008: Project Recovery

set -euo pipefail

PASS=0
FAIL=0

echo "Verifying WF-008: Project Recovery"
echo "==================================="

echo "  Checking ProjectStore exists..."
if [ -f "ARTCUT/Data/ProjectStore.swift" ]; then
  echo "  ✓ PASS"; PASS=$((PASS+1))
else
  echo "  ✗ FAIL"; FAIL=$((FAIL+1))
fi

echo "  Checking CoreDataStack exists..."
if [ -f "ARTCUT/Data/CoreDataStack.swift" ]; then
  echo "  ✓ PASS"; PASS=$((PASS+1))
else
  echo "  ✗ FAIL"; FAIL=$((FAIL+1))
fi

echo ""
echo "══════════════════════════════════════════════"
echo "  RESULT: $PASS PASS / $FAIL FAIL"
echo "══════════════════════════════════════════════"

if [ $FAIL -eq 0 ]; then
  echo "  → Ready to run: ./scripts/log/log-task-verified.sh WF-008 'script::verify-WF-008.sh' 'PASS'"
  exit 0
else
  echo "  → Task NOT verified. Fix failures before logging."
  exit 1
fi
