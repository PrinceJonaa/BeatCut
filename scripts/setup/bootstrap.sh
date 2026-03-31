#!/bin/bash
# scripts/setup/bootstrap.sh
# First-run repository setup for ARTCUT

set -euo pipefail

echo "ARTCUT Repository Bootstrap"
echo "==========================="
echo ""

# Verify we're in the repo root
if [ ! -f "CLAUDE.md" ]; then
  echo "✗ Error: Must be run from repository root (CLAUDE.md not found)"
  exit 1
fi

# Create directory structure if not exists
echo "Creating directory structure..."
mkdir -p ADR specs contracts/proto audit
mkdir -p scripts/{log,lint,verify,setup}
mkdir -p Packages/AudioML/{Sources/AudioML,Tests/AudioMLTests,Resources/Models}
mkdir -p ARTCUT/{App,Capture,CutDecision,EditEngine,Render,Federated,Data,UI,Backend}
mkdir -p Server/src
mkdir -p Database/supabase/{migrations,policies}
mkdir -p .github/workflows
echo "  ✓ Directory structure created"

# Initialize audit log if not exists
if [ ! -f "audit/AUDIT.log" ]; then
  touch audit/AUDIT.log
  echo "  ✓ Audit log initialized"
fi

# Create lock file
touch audit/.audit-lock
echo "  ✓ Audit lock file created"

# Make all scripts executable
find scripts/ -name "*.sh" -exec chmod +x {} \;
echo "  ✓ Scripts made executable"

# Install git hooks
echo "Installing git hooks..."
mkdir -p .git/hooks

cat > .git/hooks/pre-commit << 'HOOK'
#!/bin/bash
# ARTCUT pre-commit hook
# Runs tier separation and privacy invariant checks

echo "Running pre-commit checks..."

if [ -f "scripts/lint/check-imports.sh" ]; then
  bash scripts/lint/check-imports.sh || exit 1
fi

if [ -f "scripts/lint/check-privacy-invariants.sh" ]; then
  bash scripts/lint/check-privacy-invariants.sh || exit 1
fi

echo "✓ Pre-commit checks passed"
HOOK
chmod +x .git/hooks/pre-commit
echo "  ✓ Pre-commit hook installed"

echo ""
echo "══════════════════════════════════════════════"
echo "  ARTCUT repository bootstrapped successfully"
echo "  Next: Write spec files, then commit"
echo "══════════════════════════════════════════════"
