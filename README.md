# ARTCUT

**AI-powered video editing for music artists.** Beat-synced cuts, intelligent transitions, and on-device federated learning — all running locally on iOS 26.

[![CI](https://github.com/PrinceJonaa/BeatCut/actions/workflows/ci.yml/badge.svg)](https://github.com/PrinceJonaa/BeatCut/actions/workflows/ci.yml)
[![Privacy Check](https://github.com/PrinceJonaa/BeatCut/actions/workflows/privacy-check.yml/badge.svg)](https://github.com/PrinceJonaa/BeatCut/actions/workflows/privacy-check.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

---

## What is ARTCUT?

ARTCUT analyzes music tracks on-device using a quantized CultureMERT-95M model, detects beats, harmonic patterns, and song structure, then automatically suggests cut points and transitions for video clips — all synced to the music. Artists record or import clips, review AI suggestions, fine-tune on a Final Cut-style timeline, and export polished HEVC videos.

The app learns each artist's editing preferences over time through federated learning with differential privacy — your data never leaves your device.

### Key Features

- **On-Device Audio Analysis** — CultureMERT-95M INT8 on Apple Neural Engine (<200ms inference on A17 Pro)
- **Beat-Synced Recording** — Live beat grid overlay during capture
- **Intelligent Cut Placement** — Motion energy + downbeat + section-aware auto-sync
- **Transition Grammar** — Context-aware transitions (match cut, cross dissolve, whip pan, flash, blur push)
- **Dual-Mode Editing** — Simple (one-tap approve) or Deep (full timeline control)
- **Metal Compositor** — GPU-accelerated transitions with custom compute shaders
- **Liquid Glass Effects** — iOS 26 frosted glass compositing for export
- **Federated Learning** — On-device PreferenceLSTM training with (epsilon=1.0, delta=1e-5) differential privacy
- **Privacy by Design** — Zero PII in gradient uploads, CI-enforced privacy invariants

---

## Architecture

```
┌────────────────────────────────────────────────────────────┐
│  UI Layer (SwiftUI + Liquid Glass)                          │
│  TrackPicker → Recording → CutReview → Timeline → Export    │
├────────────────────────────────────────────────────────────┤
│  EditEngine Layer — A/B track interleaving, TransitionGrammar│
├────────────────────────────────────────────────────────────┤
│  CutDecision Layer — Candidate generation, preference ranking │
├────────────────────────────────────────────────────────────┤
│  AudioML (SPM Framework) — CultureMERT, BeatFM, HingeNet,  │
│  Genre, Structure, PreferenceLSTM — zero UIKit/SwiftUI deps  │
├────────────────────────────────────────────────────────────┤
│  Capture Layer — AVCaptureSession, MotionSampler, TakeManager│
├────────────────────────────────────────────────────────────┤
│  Federated Layer — DP training, gradient upload, model update │
├────────────────────────────────────────────────────────────┤
│  Rust Aggregation Server — FedAvg, Actix-web, R2 storage     │
├────────────────────────────────────────────────────────────┤
│  Database — Supabase Postgres (RLS), CoreData (local)        │
└────────────────────────────────────────────────────────────┘
```

**Dependency direction:** `UI → EditEngine → CutDecision → AudioML`. AudioML has zero UIKit/SwiftUI/AVFoundation imports (CI-enforced).

---

## Repository Structure

```
├── CLAUDE.md                    # Agent rules (CI-enforced)
├── AGENTS.md                    # Task registry
├── HANDOFF.md                   # Architecture reference
├── ADR/                         # Architectural Decision Records
├── specs/                       # Workflow specifications (WF-001 to WF-008)
├── contracts/proto/             # Protobuf boundary contracts
├── audit/                       # Append-only audit log
├── scripts/
│   ├── log/                     # Audit log entry scripts
│   ├── lint/                    # CI lint checks (imports, privacy, specs, protos)
│   ├── verify/                  # Per-workflow verification scripts
│   └── setup/                   # Bootstrap and worktree scripts
├── Packages/AudioML/            # SPM framework (CoreML inference)
├── ARTCUT/                      # iOS app (modular monolith)
│   ├── App/                     # Entry point
│   ├── Capture/                 # Camera, motion sampling, take management
│   ├── CutDecision/             # Cut candidates, ranking, training signals
│   ├── EditEngine/              # A/B track composition, transitions
│   ├── Render/                  # Metal compositor, HEVC export
│   ├── Federated/               # DP training, gradient upload, model update
│   ├── Data/                    # ProjectStore, CoreData
│   ├── UI/                      # SwiftUI views
│   └── Backend/                 # Supabase client
├── Server/                      # Rust aggregation server
├── Database/                    # Supabase schema + RLS policies
└── .github/workflows/           # CI pipelines
```

---

## Getting Started

### Prerequisites

- Xcode 16+ with iOS 26 SDK
- Swift 6.0+
- Rust 1.75+ (for aggregation server)
- Supabase CLI (optional, for database)

### Bootstrap

```bash
git clone https://github.com/PrinceJonaa/BeatCut.git
cd BeatCut
./scripts/setup/bootstrap.sh
```

This creates the directory skeleton, installs git hooks (tier separation + privacy checks), and initializes the audit log.

### Build AudioML Package

```bash
cd Packages/AudioML
swift build
swift test
```

### Build Rust Server

```bash
cd Server
cargo build
cargo test
```

### Run Lint Checks

```bash
bash scripts/lint/check-imports.sh          # Tier separation
bash scripts/lint/check-privacy-invariants.sh # Privacy invariants
bash scripts/lint/check-spec-coverage.sh    # Spec-first law
bash scripts/lint/check-proto-contracts.sh  # Proto contracts
```

---

## Workflows

| ID | Name | Layer | Description |
|----|------|-------|-------------|
| WF-001 | Track Analysis | AudioML | CultureMERT inference → beatmap |
| WF-002 | Multi-Take Recording | Capture | Camera + beat grid + motion sampling |
| WF-003 | Cut Decision Engine | CutDecision | Candidate generation + preference ranking |
| WF-004 | Edit Assembly | EditEngine | A/B track interleaving composition |
| WF-005 | Render + Export | Render | Metal compositor + HEVC export |
| WF-006 | Federated Sync | Federated | DP training + gradient upload |
| WF-007 | Model Update | Federated | Model download + atomic swap |
| WF-008 | Project Recovery | Data | Crash recovery + state consistency |

---

## Privacy & Security

ARTCUT is built with privacy as a first-class requirement:

- **On-device inference** — Audio never leaves the device (ADR-001)
- **Federated learning** — Only DP-noised gradients are uploaded, never raw behavioral data (ADR-002)
- **Zero PII in uploads** — `GradientUploadRequest` contains no `artist_id`, `user_id`, or `device_id` (CI-enforced)
- **Row-Level Security** — Supabase RLS ensures Artist A cannot read Artist B's data
- **SHA-256 model integrity** — Every model update is checksum-verified
- **HMAC-SHA256 signing** — All gradient uploads are cryptographically signed
- **Minimum cohort size** — FedAvg requires 10+ participants (never reduced)
- **R2 signed URLs** — Max 15-minute expiry, HTTPS only

### Privacy Parameters

| Parameter | Value | Enforced By |
|-----------|-------|-------------|
| Epsilon (epsilon) | 1.0 | DifferentialPrivacy.swift |
| Delta (delta) | 1e-5 | DifferentialPrivacy.swift |
| Min cohort size | 10 | aggregator.rs (CI-enforced) |
| L2 norm threshold | 3-sigma | privacy.rs |

---

## CI/CD

Three GitHub Actions workflows run on every PR:

1. **ci.yml** — Full lint suite + iOS build + Rust build
2. **spec-check.yml** — Verifies every implementation file has a spec
3. **privacy-check.yml** — Blocks merge if PII fields appear in gradient upload types

### Lint Checks

| Script | What It Checks |
|--------|----------------|
| `check-imports.sh` | No UIKit/SwiftUI/AVFoundation in AudioML |
| `check-privacy-invariants.sh` | No PII in gradient upload types |
| `check-spec-coverage.sh` | Every .swift file has a matching spec |
| `check-proto-contracts.sh` | All required .proto files exist |

---

## Architectural Decision Records

| ADR | Decision |
|-----|----------|
| [ADR-001](ADR/ADR-001-on-device-vs-cloud.md) | On-device CoreML inference |
| [ADR-002](ADR/ADR-002-federated-vs-centralized.md) | Federated learning with DP |
| [ADR-003](ADR/ADR-003-spm-hybrid-monolith.md) | SPM hybrid monolith |
| [ADR-004](ADR/ADR-004-rust-aggregation-server.md) | Rust aggregation server |
| [ADR-005](ADR/ADR-005-supabase-rls.md) | Supabase with RLS |

---

## Tech Stack

| Component | Technology |
|-----------|------------|
| iOS App | Swift 6, SwiftUI, AVFoundation, Metal, CoreML, Vision |
| ML Framework | AudioML SPM package, CultureMERT-95M INT8 |
| Server | Rust, Actix-web, FedAvg |
| Database | Supabase Postgres + RLS, CoreData (local) |
| Storage | Cloudflare R2 |
| CI | GitHub Actions |
| Contracts | Protocol Buffers |

---

## Open Questions

These items require human decisions and must not be resolved by agents:

| # | Question | Impact |
|---|----------|--------|
| OQ-1 | CultureMERT-95M bundled or downloaded on first launch? | App size, offline experience |
| OQ-2 | MusicKit entitlement for artist-owned tracks? | Legal, WF-001 |
| OQ-3 | Privacy budget UX — epsilon adjustable or fixed? | Settings, WF-006 |
| OQ-4 | Timeline editor: SwiftUI Canvas or UIKit CALayer? | Performance, WF-004 |
| OQ-5 | Minimum cohort size for FedAvg? | Privacy parameter |
| OQ-6 | Cinematic Video mode in v1 or v2? | Capture complexity |
| OQ-7 | BGProcessingTask time for LSTM retraining? | WF-006 reliability |

---

## License

This project is licensed under the MIT License — see [LICENSE](LICENSE) for details.

---

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for guidelines on how to contribute to ARTCUT.

---

## Security

See [SECURITY.md](SECURITY.md) for our security policy and how to report vulnerabilities.
