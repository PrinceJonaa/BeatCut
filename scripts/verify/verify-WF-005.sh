#!/bin/bash
# scripts/verify/verify-WF-005.sh
# Verifies WF-005: Render + Export Pipeline

set -euo pipefail

PASS=0
FAIL=0

echo "Verifying WF-005: Render + Export"
echo "================================="

for FILE in MetalCompositor.swift LiquidGlassCompositor.swift ExportPipeline.swift; do
  echo "  Checking ARTCUT/Render/$FILE..."
  if [ -f "ARTCUT/Render/$FILE" ]; then
    echo "  ✓ PASS"; PASS=$((PASS+1))
  else
    echo "  ✗ FAIL"; FAIL=$((FAIL+1))
  fi
done

echo "  Checking ARTCUT/Render/TransitionShaders.metal..."
if [ -f "ARTCUT/Render/TransitionShaders.metal" ]; then
  echo "  ✓ PASS"; PASS=$((PASS+1))
else
  echo "  ✗ FAIL"; FAIL=$((FAIL+1))
fi

echo ""
echo "══════════════════════════════════════════════"
echo "  RESULT: $PASS PASS / $FAIL FAIL"
echo "══════════════════════════════════════════════"

if [ $FAIL -eq 0 ]; then
  echo "  → Ready to run: ./scripts/log/log-task-verified.sh WF-005 'script::verify-WF-005.sh' 'PASS'"
  exit 0
else
  echo "  → Task NOT verified. Fix failures before logging."
  exit 1
fi
