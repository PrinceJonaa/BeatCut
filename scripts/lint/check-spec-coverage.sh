#!/bin/bash
# scripts/lint/check-spec-coverage.sh
# Enforces Spec-First Law: Every .swift implementation file must have a corresponding spec

set -euo pipefail

VIOLATIONS=0

echo "Checking spec coverage..."

# Check ARTCUT source files (implementation files)
for DIR in ARTCUT/Capture ARTCUT/CutDecision ARTCUT/EditEngine ARTCUT/Render ARTCUT/Federated; do
  if [ -d "$DIR" ]; then
    while IFS= read -r -d '' file; do
      # Determine which WF spec this file should map to based on directory
      LAYER=$(basename "$DIR")
      case "$LAYER" in
        Capture)      SPEC_PATTERN="specs/WF-002-*" ;;
        CutDecision)  SPEC_PATTERN="specs/WF-003-*" ;;
        EditEngine)   SPEC_PATTERN="specs/WF-004-*" ;;
        Render)       SPEC_PATTERN="specs/WF-005-*" ;;
        Federated)    SPEC_PATTERN="specs/WF-006-*" ;;
        *)            SPEC_PATTERN="" ;;
      esac

      if [ -n "$SPEC_PATTERN" ]; then
        # shellcheck disable=SC2086
        if ! ls $SPEC_PATTERN 1>/dev/null 2>&1; then
          echo "  ✗ VIOLATION: $file has no matching spec ($SPEC_PATTERN)"
          VIOLATIONS=$((VIOLATIONS + 1))
        fi
      fi
    done < <(find "$DIR" -name "*.swift" -print0)
  fi
done

# Check AudioML source files
if [ -d "Packages/AudioML/Sources/AudioML" ]; then
  while IFS= read -r -d '' file; do
    if ! ls specs/WF-001-* 1>/dev/null 2>&1; then
      echo "  ✗ VIOLATION: $file has no matching spec (specs/WF-001-*)"
      VIOLATIONS=$((VIOLATIONS + 1))
    fi
  done < <(find "Packages/AudioML/Sources/AudioML" -name "*.swift" -print0)
fi

echo ""
if [ $VIOLATIONS -eq 0 ]; then
  echo "✓ Spec coverage check PASSED — all implementation files have specs"
  exit 0
else
  echo "✗ Spec coverage check FAILED — $VIOLATIONS file(s) without specs"
  exit 1
fi
