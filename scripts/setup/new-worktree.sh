#!/bin/bash
# scripts/setup/new-worktree.sh
# Creates a new git worktree for an agent task
# Usage: ./scripts/setup/new-worktree.sh T-104 wt-T-104 feat/WF-001-audio-ml-pipeline

set -euo pipefail

TASK_ID=${1:?"Usage: $0 <TASK_ID> <WORKTREE_NAME> <BRANCH_NAME>"}
WORKTREE_NAME=${2:?"Usage: $0 <TASK_ID> <WORKTREE_NAME> <BRANCH_NAME>"}
BRANCH_NAME=${3:?"Usage: $0 <TASK_ID> <WORKTREE_NAME> <BRANCH_NAME>"}

WORKTREE_PATH="../artcut-$WORKTREE_NAME"

echo "Creating worktree for task $TASK_ID"
echo "  Worktree: $WORKTREE_PATH"
echo "  Branch:   $BRANCH_NAME"
echo ""

# Create worktree
git worktree add "$WORKTREE_PATH" -b "$BRANCH_NAME"
echo "  ✓ Worktree created at $WORKTREE_PATH"

# Copy .env.local if present
if [ -f ".env.local" ]; then
  cp .env.local "$WORKTREE_PATH/.env.local"
  echo "  ✓ .env.local copied"
fi

echo ""
echo "══════════════════════════════════════════════"
echo "  Worktree ready. Next steps:"
echo "  1. cd $WORKTREE_PATH"
echo "  2. Run: ./scripts/log/log-task-started.sh $TASK_ID 'agent::AGENT_NAME' 'Starting task'"
echo "══════════════════════════════════════════════"
