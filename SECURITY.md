# Security Policy

## Reporting a Vulnerability

If you discover a security vulnerability in ARTCUT, please report it responsibly.

**Do NOT open a public issue for security vulnerabilities.**

Instead, please email security concerns to the maintainers directly. Include:

1. Description of the vulnerability
2. Steps to reproduce
3. Potential impact
4. Suggested fix (if any)

We will acknowledge receipt within 48 hours and provide a detailed response within 7 days.

## Security Model

ARTCUT's security is built around several invariants enforced by CI:

### Privacy Invariants (P0)

| Invariant | Enforcement |
|-----------|-------------|
| No PII in `GradientUploadRequest` | `scripts/lint/check-privacy-invariants.sh` + CI |
| No `artist_id`, `user_id`, `device_id` in gradient types | CI blocks merge permanently |
| Supabase service role key not in client bundle | `scripts/lint/check-secrets.sh` |

### Data Protection

| Control | Status |
|---------|--------|
| On-device audio processing (never transmitted) | Enforced |
| Differential privacy (epsilon=1.0, delta=1e-5) | Enforced |
| Minimum cohort size = 10 for FedAvg | Enforced (CI) |
| Gradient L2 norm outlier rejection (>3-sigma) | Enforced |
| HMAC-SHA256 payload signing | Enforced |
| SHA-256 model integrity verification | Enforced |
| R2 signed URLs (max 15min, HTTPS only) | Enforced |

### Access Control

| Control | Status |
|---------|--------|
| Supabase RLS on all tables (default deny) | Enforced |
| Artist A cannot read Artist B's rows | P0 requirement |
| Row-Level Security test suite | Required for v1 |
| Cloudflare WAF rate limiting (10 req/cohort/hour) | Pre-v1 gate |

### Secrets Management

- Server URLs, R2 credentials, and Supabase keys are loaded from environment variables (`.env.local`, gitignored)
- No secrets are hardcoded in Swift or Rust source
- The Supabase service role key must never appear in the client bundle

## Pre-v1 Security Gates

These items must pass verification before v1 launch:

| Priority | Check | Script |
|----------|-------|--------|
| P0 | RLS policy: Artist A cannot read Artist B's rows | `verify-rls-policies.sh` |
| P0 | SHA-256 model integrity on app launch | `verify-model-integrity.sh` |
| P0 | HMAC-SHA256 gradient signing | `verify-gradient-signing.sh` |
| P0 | WAF rate limiting | `verify-rate-limiting.sh` |
| P1 | DP noise satisfies (epsilon=1.0, delta=1e-5) | `verify-differential-privacy.sh` |
| P1 | MIN_COHORT_SIZE=10 enforced | `verify-cohort-minimum.sh` |
| P1 | Gradient outlier rejection | `verify-outlier-rejection.sh` |
| P1 | No stack traces in error responses | `verify-error-responses.sh` |
| P2 | R2 signed URL expiry <= 15min | `verify-r2-urls.sh` |
| P2 | Keychain model checksum storage | `verify-keychain-storage.sh` |

## Supported Versions

| Version | Supported |
|---------|-----------|
| 0.1.x (current) | Yes |

## Dependencies

We monitor dependencies for known vulnerabilities:

- **Swift**: SPM packages audited for security
- **Rust**: `cargo audit` run in CI
- **Protobuf**: Contracts are versioned; breaking changes require ADR + migration
