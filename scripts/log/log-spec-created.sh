#!/bin/bash
# scripts/log/log-spec-created.sh
# Usage: ./scripts/log/log-spec-created.sh WF-001 "human::jona" "Track Analysis spec committed"

set -euo pipefail

TASK_ID=${1:?"Usage: $0 <TASK_ID> <ACTOR> <MESSAGE>"}
ACTOR=${2:?"Usage: $0 <TASK_ID> <ACTOR> <MESSAGE>"}
MESSAGE=${3:?"Usage: $0 <TASK_ID> <ACTOR> <MESSAGE>"}
TIMESTAMP=$(date -u '+%Y-%m-%d %H:%M:%S UTC')
ENTRY="[$TIMESTAMP] SPEC_CREATED $TASK_ID $ACTOR :: $MESSAGE"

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
