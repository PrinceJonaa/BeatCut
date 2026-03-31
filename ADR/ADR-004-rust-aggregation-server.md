# ADR-004: Rust Aggregation Server

**Status:** Accepted
**Date:** 2026-03-31
**Deciders:** Jona

## Context

The federated learning pipeline needs a server to receive DP gradient uploads, validate them, and perform FedAvg aggregation. Need to choose server technology.

## Decision

**Rust with Actix-web.**

- Memory safety without GC for gradient tensor operations
- Actix-web for HTTP endpoints
- Cloudflare R2 for model artifact storage
- WAF rate limiting: 10 req/cohort/hour

## Consequences

- Rust expertise required for server maintenance
- Strong memory safety guarantees for security-critical gradient handling
- Low operational cost (single binary deployment)
- R2 integration for model distribution
