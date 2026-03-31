# ADR-002: Federated vs Centralized Learning

**Status:** Accepted
**Date:** 2026-03-31
**Deciders:** Jona

## Context

ARTCUT's preference model (PreferenceLSTM) learns from artist editing behavior to improve cut suggestions over time. Training data (which cuts artists accept/reject/nudge) must be collected and used for model improvement.

## Decision

**Federated learning with differential privacy.**

- Training happens on-device using CreateML UpdateTask
- Only DP-noised gradient deltas leave the device
- Rust aggregation server performs FedAvg across cohorts
- No raw behavioral data ever uploaded
- Privacy budget: (epsilon=1.0, delta=1e-5)
- Minimum cohort size: 10 (enforced server-side)

## Consequences

- More complex than centralized training
- Requires Rust aggregation server (T-103)
- Model convergence is slower than centralized
- Strong privacy guarantees — no artist behavior data on server
- Gradient uploads contain zero PII (CI-enforced)
