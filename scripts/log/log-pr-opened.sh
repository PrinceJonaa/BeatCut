#!/bin/bash
# scripts/log/log-pr-opened.sh
# Usage: ./scripts/log/log-pr-opened.sh WF-001 "agent::claude-code-1" "PR #3 opened: feat/WF-001-audio-ml-pipeline"

set -euo pipefail

TASK_ID=${1:?"Usage: $0 <TASK_ID> <ACTOR> <MESSAGE>"}
ACTOR=${2:?"Usage: $0 <TASK_ID> <ACTOR> <MESSAGE>"}
MESSAGE=${3:?"Usage: $0 <TASK_ID> <ACTOR> <MESSAGE>"}
TIMESTAMP=$(date -u '+%Y-%m-%d %H:%M:%S UTC')
ENTRY="[$TIMESTAMP] PR_OPENED $TASK_ID $ACTOR :: $MESSAGE"

echo ""
echo "══════════════════════════════════════════════"
echo "  AUDIT LOG ENTRY TO BE WRITTEN:"
echo ""
echo "  $ENTRY"
echo ""
echo "══════════════════════════════════════════════"
echo ""
read -p "Type 'confirm' to write this entry to AUDIT.log: " CONFIRMATION

if [ "$CONFIRMATION" = "confirm" ]; then
  exec 200>audit/.audit-lock
  flock -x 200
  echo "$ENTRY" >> audit/AUDIT.log
  echo "✓ Entry written."
  flock -u 200
else
  echo "✗ Cancelled. Nothing written."
  exit 1
fi
