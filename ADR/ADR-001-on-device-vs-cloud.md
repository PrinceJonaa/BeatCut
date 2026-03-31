# ADR-001: On-Device vs Cloud Inference

**Status:** Accepted
**Date:** 2026-03-31
**Deciders:** Jona

## Context

ARTCUT needs to run audio analysis (beat detection, genre classification, structure segmentation) on user-provided music tracks. The decision is whether to run inference on-device using CoreML or offload to a cloud service.

## Decision

**On-device CoreML inference.**

- CultureMERT-95M model quantized to INT8 runs on Apple Neural Engine
- Target latency: <200ms on A17 Pro
- No network dependency for core functionality
- User audio never leaves the device (privacy by design)

## Consequences

- App binary size increases (~40MB for model, or downloaded on first launch — see OQ-1)
- Older devices (pre-A15) may have degraded performance
- Model updates require federated learning pipeline (WF-006/WF-007)
- No server-side audio processing infrastructure needed
