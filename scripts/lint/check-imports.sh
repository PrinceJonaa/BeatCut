#!/bin/bash
# scripts/lint/check-imports.sh
# Enforces Tier Separation Law: AudioML must have zero UIKit/SwiftUI/AVFoundation imports

set -euo pipefail

AUDIOML_DIR="Packages/AudioML/Sources"
VIOLATIONS=0

echo "Checking tier separation in AudioML..."

if [ -d "$AUDIOML_DIR" ]; then
  while IFS= read -r -d '' file; do
    for IMPORT in "import UIKit" "import SwiftUI" "import AVFoundation"; do
      if grep -v '^\s*//' "$file" | grep -q "^$IMPORT"; then
        echo "  ✗ VIOLATION: $file contains '$IMPORT'"
        VIOLATIONS=$((VIOLATIONS + 1))
      fi
    done
  done < <(find "$AUDIOML_DIR" -name "*.swift" -print0)
fi

echo ""
if [ $VIOLATIONS -eq 0 ]; then
  echo "✓ Tier separation check PASSED — no forbidden imports in AudioML"
  exit 0
else
  echo "✗ Tier separation check FAILED — $VIOLATIONS violation(s) found"
  echo "  AudioML must not import UIKit, SwiftUI, or AVFoundation"
  exit 1
fi
