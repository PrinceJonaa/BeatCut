# Contributing to ARTCUT

Thank you for your interest in contributing to ARTCUT! This document outlines our development process and the rules every contributor must follow.

## Before You Start

1. **Read [CLAUDE.md](CLAUDE.md)** — This contains the non-negotiable rules enforced by CI. Violations block merge.
2. **Read the relevant spec** in `specs/` for the workflow you're working on.
3. **Check [AGENTS.md](AGENTS.md)** to see if the task is already assigned.

## Development Workflow

### 1. Spec First

No implementation file may exist without a corresponding spec. Write and commit the spec before writing any code.

```bash
# Write the spec
vim specs/WF-XXX-component-name.spec.md

# Log it
./scripts/log/log-spec-created.sh WF-XXX "human::your-name" "Description"

# Commit the spec
git commit -m "spec(WF-XXX): description of the spec"
```

### 2. Branch Conventions

```
main                    — Protected, CI required, no direct pushes
feat/WF-XXX-description — Feature branches (one per task)
fix/WF-XXX-description  — Bug fix branches
spec/WF-XXX             — Spec-only branches
```

### 3. Agent Worktrees

If you're an agent (Claude Code, Codex, etc.), use isolated worktrees:

```bash
./scripts/setup/new-worktree.sh T-XXX wt-T-XXX feat/WF-XXX-description
```

### 4. Commit Messages

```
type(WF-XXX): short description

Types: feat | fix | spec | contract | audit | ci | refactor | test | docs
```

Examples:
```
spec(WF-001): add track analysis spec with acceptance criteria
feat(WF-001): implement CultureMERT CoreML wrapper in AudioML SPM
contract(beatmap): add harmonic_scores field to beatmap.proto v1.1
fix(WF-003): correct downbeat bonus calculation in cut candidate scoring
```

### 5. Verification

Before opening a PR, run the verification script for your task:

```bash
bash scripts/verify/verify-WF-XXX.sh
```

All lint checks must also pass:

```bash
bash scripts/lint/check-imports.sh
bash scripts/lint/check-privacy-invariants.sh
bash scripts/lint/check-spec-coverage.sh
bash scripts/lint/check-proto-contracts.sh
```

## Rules (CI-Enforced)

### Tier Separation

The dependency direction is strict: `UI → EditEngine → CutDecision → AudioML`.

- **AudioML** (`Packages/AudioML/Sources/`) must NOT import UIKit, SwiftUI, or AVFoundation.
- **UI** must NOT import AudioML directly — use bridging types.

### Privacy Invariants

- `GradientUploadRequest` and related types must NEVER contain `artist_id`, `user_id`, `device_id`, or any PII.
- `MIN_COHORT_SIZE` must never be reduced below 10.
- Server URLs, R2 credentials, and Supabase keys must come from environment variables, never hardcoded.

### Protobuf Contracts

All data crossing a layer boundary must use types defined in `contracts/proto/`. No raw dictionaries or untyped JSON at boundaries.

### Audit Log

Never edit `audit/AUDIT.log` directly. Use only the scripts in `scripts/log/`, and only after human confirmation.

## What NOT to Do

1. Do not push directly to `main`
2. Do not create implementation files before the spec is merged
3. Do not add UIKit/SwiftUI/AVFoundation imports to AudioML
4. Do not add PII fields to gradient upload types
5. Do not hardcode server URLs or credentials
6. Do not simplify the A/B track interleaving pattern in EditAssembler
7. Do not reduce MIN_COHORT_SIZE below 10
8. Do not access Metal resources from the main thread
9. Do not mark tasks complete without running the verification script
10. Do not resolve Open Questions (OQ-1 through OQ-7) without human decision

## PR Requirements

A PR may not be merged unless:

- [ ] CI passes (all lint + spec coverage checks)
- [ ] Verification script for the task exits 0
- [ ] Audit log shows `TASK_VERIFIED: PASS` for the task
- [ ] At least one human review approval
- [ ] No privacy invariant violations
- [ ] No tier separation violations
- [ ] Spec committed before implementation

## Getting Help

- Open an issue for bugs or feature requests
- Check the ADR files for architectural context
- Read the relevant spec in `specs/` for implementation details
- Review `HANDOFF.md` for the full system architecture reference
