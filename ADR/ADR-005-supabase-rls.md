# ADR-005: Supabase with Row-Level Security

**Status:** Accepted
**Date:** 2026-03-31
**Deciders:** Jona

## Context

ARTCUT needs a backend database for artist profiles, project metadata, model versions, and export asset references. Need to choose database and access control strategy.

## Decision

**Supabase Postgres with Row-Level Security (RLS).**

- All tables have RLS enabled with default deny
- Artist A cannot read Artist B's rows on any table (P0 security requirement)
- Service role key never appears in client bundle
- RLS policy test suite must achieve 100% coverage before v1 launch

## Consequences

- Strong multi-tenant isolation without application-level access control
- RLS policies must be carefully tested (dedicated verification script)
- Supabase provides auth, realtime, and storage out of the box
- No custom backend needed for CRUD operations
