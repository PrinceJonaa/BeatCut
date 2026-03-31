# ARTCUT — Rules for All Agents

**These rules are enforced by CI. Violations block merge.**

## 1. Spec-First Law

No implementation file may exist without a corresponding spec file. Every `.swift` file in `Sources/` must have a matching `specs/WF-XXX-component-name.spec.md` that was committed first. The audit log must show the spec commit predating the implementation commit.

## 2. Deterministic Log Law

The audit log (`audit/AUDIT.log`) is never edited by hand and never modified by an AI. The only permitted writers are the scripts in `scripts/log/`. Every log entry is produced by running a script, which prints the proposed entry for human review, then appends it only after the human types `confirm`. No exceptions.

## 3. Tier Separation Law

The three primary layers — AudioML, EditEngine, UI — never import from each other bidirectionally. Dependency direction is strict: `UI -> EditEngine -> AudioML`. AudioML has zero UIKit/SwiftUI/AVFoundation imports. Any violation fails the `scripts/lint/check-imports.sh` script and blocks CI.

## 4. Protobuf Contract Law

All data crossing a layer boundary uses the types defined in `contracts/proto/`. No raw dictionaries, no Codable structs, no untyped JSON at boundaries. Contracts are versioned. Breaking a contract requires a new version, an ADR entry, and a migration path.

## 5. One Agent, One Worktree Law

Agents work in isolated git worktrees. No agent modifies the main branch directly. All agent work goes through a PR. Worktree names follow `wt-WF-XXX-agent-name`. Humans review before merge.

## 6. No Hallucinated Progress Law

An agent may not mark a task complete without running the verification script for that task. The verification script writes a `PASS` or `FAIL` entry to the audit log. A task is only complete when the audit log shows `TASK_VERIFIED: PASS` for its task ID.

## 7. Privacy Invariant Law

The string `artist_id`, `user_id`, `device_id`, or any personally identifying field must never appear in the `GradientUploadRequest` struct or any type that flows to the aggregation server. CI runs `scripts/lint/check-privacy-invariants.sh` on every PR. Failure blocks merge permanently.

## What Agents Must NOT Do

1. Do not write to `audit/AUDIT.log` directly. Use only `scripts/log/` scripts, and only after human confirmation.
2. Do not create implementation files before the spec for that workflow is merged.
3. Do not add any `import UIKit`, `import SwiftUI`, or `import AVFoundation` anywhere inside `Packages/AudioML/Sources/`.
4. Do not add `artist_id`, `user_id`, `device_id`, or any equivalent field to any type in `contracts/proto/gradient_upload.proto`.
5. Do not mark a task complete in AGENTS.md without running the verification script and getting exit 0.
6. Do not push directly to `main`. All work goes through PRs.
7. Do not hardcode the aggregation server URL, R2 credentials, or Supabase service key anywhere in Swift or Rust source. Use environment variables loaded from `.env.local` (gitignored).
8. Do not break the A/B track interleaving pattern in `EditAssembler.swift`.
9. Do not reduce `MIN_COHORT_SIZE` below 10 under any circumstances.
10. Do not fetch or access any `MTLDevice`, `CVMetalTextureCache`, or Metal resources from the main thread.

## Commit Message Conventions

```
type(WF-XXX): short description

Types: feat | fix | spec | contract | audit | ci | refactor | test | docs
```

## Open Questions (Do NOT Resolve Without Human Decision)

- OQ-1: Is CultureMERT-95M bundled or downloaded on first launch?
- OQ-2: MusicKit entitlement status for artist-owned tracks?
- OQ-3: Privacy budget configuration UX — is epsilon adjustable or fixed at 1.0?
- OQ-4: Timeline editor: SwiftUI Canvas or UIKit CALayer?
- OQ-5: Minimum cohort size for FedAvg? (Privacy parameter.)
- OQ-6: Cinematic Video mode in v1 or deferred to v2?
- OQ-7: Does BGProcessingTask provide enough time for full LSTM retraining?
