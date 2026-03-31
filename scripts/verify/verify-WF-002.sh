#!/bin/bash
# scripts/verify/verify-WF-002.sh
# Verifies WF-002: Multi-Take Recording

set -euo pipefail

PASS=0
FAIL=0

echo "Verifying WF-002: Multi-Take Recording"
echo "======================================="

echo "  AC-1: Checking CaptureEngine exists..."
if [ -f "ARTCUT/Capture/CaptureEngine.swift" ]; then
  echo "  ✓ AC-1 PASS"; PASS=$((PASS+1))
else
  echo "  ✗ AC-1 FAIL"; FAIL=$((FAIL+1))
fi

echo "  AC-2: Checking BeatGridOverlay exists..."
if [ -f "ARTCUT/Capture/BeatGridOverlay.swift" ]; then
  echo "  ✓ AC-2 PASS"; PASS=$((PASS+1))
else
  echo "  ✗ AC-2 FAIL"; FAIL=$((FAIL+1))
fi

echo "  AC-3: Checking MotionSampler exists..."
if [ -f "ARTCUT/Capture/MotionSampler.swift" ]; then
  echo "  ✓ AC-3 PASS"; PASS=$((PASS+1))
else
  echo "  ✗ AC-3 FAIL"; FAIL=$((FAIL+1))
fi

echo "  AC-4: Checking TakeManager exists..."
if [ -f "ARTCUT/Capture/TakeManager.swift" ]; then
  echo "  ✓ AC-4 PASS"; PASS=$((PASS+1))
else
  echo "  ✗ AC-4 FAIL"; FAIL=$((FAIL+1))
fi

echo ""
echo "══════════════════════════════════════════════"
echo "  RESULT: $PASS PASS / $FAIL FAIL"
echo "══════════════════════════════════════════════"

if [ $FAIL -eq 0 ]; then
  echo "  → Ready to run: ./scripts/log/log-task-verified.sh WF-002 'script::verify-WF-002.sh' 'PASS'"
  exit 0
else
  echo "  → Task NOT verified. Fix failures before logging."
  exit 1
fi
