# ADR-003: SPM Hybrid Monolith Architecture

**Status:** Accepted
**Date:** 2026-03-31
**Deciders:** Jona

## Context

ARTCUT has multiple layers (AudioML, Capture, CutDecision, EditEngine, Render, Federated, UI). Need to decide between full modularization (many SPM packages) or monolith with one extracted framework.

## Decision

**Hybrid monolith: AudioML as SPM package, everything else in the main app target.**

- `Packages/AudioML/` is a standalone SPM framework with zero UIKit/SwiftUI/AVFoundation deps
- All other layers live in `ARTCUT/` as a modular monolith with folder-based separation
- Tier separation enforced by lint scripts, not by build system

## Consequences

- Simpler build configuration than full multi-package
- AudioML can be tested independently without iOS simulator
- Tier separation violations caught at lint time, not compile time
- Future extraction of other layers is straightforward if needed
